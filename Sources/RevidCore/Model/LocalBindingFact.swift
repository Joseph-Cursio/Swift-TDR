/// One local binding in a test body, for D12's cross-revision pairing of locals.
///
/// Subjects, expected values and input literals refer to locals by placeholder
/// (`⟨id⟩`) instead of by spelling. The comparator pairs the base and head bindings
/// (by name, then by identical definition) and inlines only the bindings it cannot pair.
public struct LocalBindingFact: Hashable, Sendable, Codable {
    /// D12: where a binding's value comes from. Name pairing needs compatible kinds: an
    /// initializer and a destructured binding pair with each other, and a for-in, pattern or
    /// nested-function binding only with one of its own kind. Closure parameters never pair by
    /// name, only by identical pairing definition.
    public enum Kind: String, Hashable, Sendable, Codable {
        /// `let x = e`, `if let x = e`, `if let x`, `[x = e]`, or `let x: T` assigned later.
        case initializer
        /// `for x in seq`, including a destructured loop variable.
        case forIn = "for-in"
        /// `let (a, b) = e`.
        case destructured
        /// A `catch`, `case` or other pattern binding, or a nested function's parameter.
        case pattern
        /// A closure parameter.
        case closureParameter = "closure-parameter"
        /// `func name(…) { … }` declared in the body: a callee of that name resolves to it.
        case nestedFunction = "nested-function"

        /// D12: the kinds that may pair by name with each other.
        public var pairingGroup: Int {
            switch self {
            case .initializer, .destructured:
                0

            case .pattern:
                1

            case .closureParameter:
                2

            case .forIn:
                3

            case .nestedFunction:
                4
            }
        }
    }

    /// D12: what separates the initializer part of a definition or inline form from each mutation.
    public static let mutationSeparator = " ⟨mut⟩ "

    /// D12: a comparison initializer (`a == b`, `count >= 3`) read like an assertion condition.
    public struct Comparison: Hashable, Sendable, Codable {
        /// The comparison operator, mirrored when a literal is on the left of an ordering relation.
        public var relation: String
        /// The non-literal operands' canonical text, with locals as placeholders.
        public var subject: String
        /// The literal operands' canonical text (expected values).
        public var expected: [String]

        public init(relation: String, subject: String, expected: [String]) {
            self.relation = relation
            self.subject = subject
            self.expected = expected
        }
    }

    /// Unique within one body, in declaration order.
    public var id: Int
    /// The binding's spelling.
    public var name: String
    /// The *pairing definition*: canonical text of what the binding stands for, with literals
    /// masked as `#lit` and references to other locals as `⟨id⟩`: the initializer (for an
    /// uninitialised binding, its single later assignment), `for-in(seq)`, `init #index` for a
    /// destructured binding, a pattern binding's source (`catch#k`, or `case( value )` with the
    /// pattern and the binding's position in it), a closure parameter's call (`for-in(seq)` for a
    /// `seq.forEach` closure, `closure-param( receiver . name ( arguments ) )#index` for another call (its non-closure
    /// arguments, when it has any),
    /// `closure-param#depth.index` otherwise), or a nested function's canonical signature and
    /// body; then each of ``mutations`` with literals masked, after ``mutationSeparator``.
    /// A nested function's parameter reads `fparam#depth.index` (its function's nesting depth and
    /// its position). `nil` only for a pattern binding whose source is unknown; it then compares
    /// by a marked spelling.
    public var definition: String?
    /// D12: the binding's kind.
    public var kind: Kind
    /// D12: the binding has ``mutations``. A `var` with none is treated like a `let`.
    public var isReassigned: Bool
    /// D12: the *inline form*: the definition with literal values kept. An unpaired binding
    /// reads as this. `nil` exactly when ``definition`` is.
    public var inlineForm: String?
    /// D12: the initializer is a single literal (an expected value when it fills a comparison
    /// operand), and ``inlineForm`` is written like an expected value.
    public var isLiteral: Bool
    /// D12, D13: indexes into ``BodyFacts/inputLiterals`` of the initializer literals that read
    /// as expected values, so they are not inputs. For a literal binding, recorded when some use
    /// of it is a whole operand of an assertion's comparison with no literal operand, or a whole
    /// tolerance: there it is an expected value, paired or not. For a ``comparison`` binding, its
    /// expected operands' literals, recorded when some use of it is the whole subject of a truth
    /// assertion. Uses inside assertion messages do not count.
    public var expectedLiteralInputs: [Int]
    /// D12: for a binding initialised with a comparison (`let ok = a == b`), that comparison
    /// read like an assertion condition. A truth or `false` assertion whose whole subject is this
    /// binding, paired or not, reads as the comparison (negated for `false`).
    public var comparison: Comparison?
    /// D12: for a binding with ``mutations``, its value after `m` of them, for each `m` from 0
    /// through their count, written like an expected value when it is a single literal (the
    /// initializer for `m == 0`, then an unconditional plain assignment of a literal), else `nil`.
    /// A use after `m` mutations whose value is a literal counts as that literal for promotion,
    /// like a literal `let`. Empty for a binding without mutations (see ``isLiteral``).
    public var valueLiterals: [String?]
    /// D12: the binding's mutations in source order, as canonical text with literal values kept
    /// and the binding itself written `⟨self⟩`: each assignment to it (`⟨self⟩ = make ( )`), and,
    /// when it is declared `var`, each assignment to a member or element of it
    /// (`⟨self⟩ . name = "x"`), each call passing it `inout` and each method call on it
    /// (`⟨self⟩ . start ( )`). A mutation after every use of the binding is dropped; a use after
    /// only `m` of them reads `⟨id~m⟩`. A `var` with none is treated like a `let`.
    public var mutations: [String]

    public init(
        id: Int,
        name: String,
        definition: String?,
        kind: Kind = .initializer,
        isReassigned: Bool = false,
        inlineForm: String? = nil,
        isLiteral: Bool = false,
        expectedLiteralInputs: [Int] = [],
        comparison: Comparison? = nil,
        mutations: [String] = [],
        valueLiterals: [String?] = []
    ) {
        self.id = id
        self.name = name
        self.definition = definition
        self.kind = kind
        self.isReassigned = isReassigned
        self.inlineForm = inlineForm
        self.isLiteral = isLiteral
        self.expectedLiteralInputs = expectedLiteralInputs
        self.comparison = comparison
        self.mutations = mutations
        self.valueLiterals = valueLiterals
    }

    /// Decodes a fact; one written without `valueLiterals` has none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        definition = try container.decodeIfPresent(String.self, forKey: .definition)
        kind = try container.decode(Kind.self, forKey: .kind)
        isReassigned = try container.decode(Bool.self, forKey: .isReassigned)
        inlineForm = try container.decodeIfPresent(String.self, forKey: .inlineForm)
        isLiteral = try container.decode(Bool.self, forKey: .isLiteral)
        expectedLiteralInputs = try container.decode([Int].self, forKey: .expectedLiteralInputs)
        comparison = try container.decodeIfPresent(Comparison.self, forKey: .comparison)
        mutations = try container.decode([String].self, forKey: .mutations)
        valueLiterals = try container.decodeIfPresent([String?].self, forKey: .valueLiterals) ?? []
    }
}
