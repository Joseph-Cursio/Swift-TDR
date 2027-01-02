extension StandInSwift {
    /// The stand-in itself. Perl, as each Mac and each Linux with git has it, and a shell can't leave its session.
    ///
    /// What it writes for `swift test` has the shape of Swift 6.4's event stream, for tests written as
    /// `@Test func total() {`, in no suite. It stops with an error on any other. A failing test fails at its first
    /// `#expect`.
    static let script = #"""
        #!/usr/bin/perl
        use strict;
        use warnings;
        use Cwd ();
        use File::Find ();
        use POSIX ();

        my $folder = 'FOLDER';
        my $line = join ' ', @ARGV;
        sub note {
            my ($name, $text) = @_;
            open my $file, '>>', "$folder/$name" or die "$name: $!";
            print $file "$text\n";
            close $file;
        }

        # Starts a process that holds none of TD-Review's output, as a server a test starts would.
        sub start {
            my ($detaches) = @_;
            my $pid = fork;
            die "fork: $!" unless defined $pid;
            if ($pid) {
                note('started', $pid);
                return;
            }
            POSIX::setsid() if $detaches;
            POSIX::close($_) for 3 .. 255;
            open STDIN, '<', '/dev/null';
            open STDOUT, '>', '/dev/null';
            open STDERR, '>', '/dev/null';
            exec 'sleep', '120';
        }

        # On Linux, Foundation's Process counts as running until nothing holds the socket it hands down.
        POSIX::close($_) for 3 .. 255;
        note('started', $$);
        my (%broken, %cells, $wait, $detach);
        open my $settings, '<', "$folder/settings" or die "settings: $!";
        while (<$settings>) {
            chomp;
            my ($what, @values) = split /\t/;
            if ($what eq 'broken') { $broken{$values[0]} = $values[1] }
            if ($what eq 'wait') { $wait = $values[0] }
            if ($what eq 'detach') { $detach = 1 }
            if ($what eq 'cell') { $cells{"$values[0] $values[1]"} = [@values[2 .. 4]] }
        }
        close $settings;

        # A test that writes to a closed pipe would go on where it ends in a terminal (E156).
        note('problems', "$line ignores SIGPIPE") if ($SIG{PIPE} // '') eq 'IGNORE';
        my $root = Cwd::getcwd();
        my $stage = $ARGV[0] eq 'test' ? 'tests' : $line =~ /--build-tests/ ? 'builds'
            : $line eq '--version' ? 'compares' : 'other';
        note('variables', join "\t", $stage, sort keys %ENV);
        note('hangup', $SIG{HUP} // 'DEFAULT') if $stage eq 'tests';
        start(0) if $stage eq 'tests' || $stage eq ($wait // '');
        start(1) if $stage eq 'tests' && $detach;
        # SwiftPM's lock files, one under a name that only the package knows, as for a binary target.
        if ($stage eq 'builds') {
            (my $locked = $root) =~ s{[/:]}{_}g;
            for my $part ('', '_workspace-state.json', '_Package.resolved', '_artifacts_lint_LintBinary') {
                (my $path = "$ENV{TMPDIR}/${locked}_.build$part.lock") =~ s{//}{/}g;
                open my $lock, '>', $path or die "$path: $!";
                close $lock;
                note('locks', $path);
            }
        }
        if ($stage eq ($wait // '') && !-e "$folder/released") {
            note('waiting', $stage);
            # No longer than the tests that started it, which may have been stopped.
            for (1 .. 1200) {
                last if -e "$folder/released" || !kill 0, TESTS;
                select undef, undef, undef, 0.1;
            }
            exit 1 unless -e "$folder/released";
        }
        if ($line eq '--version') {
            print "VERSION\n";
            exit 0;
        }
        if ($line =~ /--show-bin-path/) {
            print "$root/.build/debug\n";
        }
        if ($stage eq 'builds') {
            my ($revision) = $root =~ m{/(base|head)/workspace};
            if (my $file = $broken{$revision // ''}) {
                print "$root/$file:1:1: error: BUILD_ERROR\n";
                exit 1;
            }
        }
        exit 0 unless $stage eq 'tests';

        my ($stream) = $line =~ /--event-stream-output-path (\S+)/ or die "no event stream is asked for";
        my ($arm) = $stream =~ m{/(R[01][01])/} or die "no arm in $stream";
        # A scenario fails when the stand-in does: TD-Review would take this for a crash of the package's tests.
        $SIG{__DIE__} = sub { note('problems', $_[0]) };
        my @filters = map { $ARGV[$_ - 1] eq '--filter' ? $ARGV[$_] : () } 1 .. $#ARGV;

        sub json {
            my ($text) = @_;
            $text =~ s/(["\\])/\\$1/g;
            return "\"$text\"";
        }
        sub record {
            my ($kind, $payload) = @_;
            return "{\"kind\":\"$kind\",\"payload\":{$payload},\"version\":\"6.4.0\"}\n";
        }
        sub place {
            my ($module, $path, $row, $column) = @_;
            my ($name) = $path =~ m{([^/]+)$};
            return '"sourceLocation":{"fileID":' . json("$module/$name") . ',"filePath":' . json("$root/$path")
                . ",\"line\":$row,\"column\":$column}";
        }

        my @paths;
        if (-d 'Tests') {
            File::Find::find({ no_chdir => 1, wanted => sub { push @paths, $_ if /\.swift$/ } }, 'Tests');
        }
        my ($tests, $events, $failed, %found) = ('', '', 0);
        for my $path (sort @paths) {
            my ($module, $name) = $path =~ m{^Tests/([^/]+)/(?:.*/)?([^/]+)$} or next;
            open my $source, '<', $path or die "$path: $!";
            my @lines = <$source>;
            close $source;
            for my $index (0 .. $#lines) {
                next unless $lines[$index] =~ /\@Test\b/;
                $lines[$index] =~ /^\@Test func (`[^`]+`|\w+)\(\)/
                    or die "$path: the stand-in can't read $lines[$index]";
                my $test = "$1()";
                my $row = $index + 1;
                my $id = "$module.$test/$name:$row:2";
                next if @filters && !grep { $id =~ /$_/ } @filters;
                my $key = json($id);
                $tests .= record('test',
                    "\"kind\":\"function\",\"id\":$key,\"name\":" . json($test) . ',' . place($module, $path, $row, 2));
                $events .= record('event', "\"kind\":\"testStarted\",\"messages\":[],\"testID\":$key");
                if (my $cell = $cells{"$arm $module/$test"}) {
                    $found{"$arm $module/$test"} = 1;
                    my ($outcome, $message, $detail) = @$cell;
                    if ($outcome ne 'PASS') {
                        my ($at) = grep { $lines[$_] =~ /#expect/ } $index .. $#lines;
                        my $column = index($lines[$at // $index], '#expect') + 1;
                        my $issue = '{"isFailure":true,"isKnown":false,"severity":"error",'
                            . place($module, $path, ($at // $index) + 1, $column || 1) . '}';
                        my $texts = '{"symbol":"fail","text":' . json($message) . '}';
                        $texts .= ',{"symbol":"details","text":' . json($detail) . '}'
                            if defined $detail && $detail ne '';
                        $events .= record('event',
                            "\"kind\":\"issueRecorded\",\"issue\":$issue,\"messages\":[$texts],\"testID\":$key");
                        $failed = 1;
                    }
                }
                $events .= record('event', "\"kind\":\"testEnded\",\"messages\":[],\"testID\":$key");
            }
        }
        for my $cell (grep { /^$arm / && !@filters } keys %cells) {
            die "The scenario gives a result for a test there isn't: $cell" unless $found{$cell};
        }
        open my $output, '>>', $stream or die "$stream: $!";
        print $output $tests, record('event', '"kind":"runStarted","messages":[]'), $events,
            record('event', '"kind":"runEnded","messages":[]');
        close $output;
        exit $failed;

        """#
}
