// E101's width probe: 150 async tests that sleep 300 ms, 150 sync tests that sleep 50 ms, and a free
// function that traps 100 ms in when TRAP=1, all in one Swift Testing process.
import Testing
import Foundation
import Lib

@Suite struct AsyncCrowd {
    @Test func a000() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(0) == 0) }
    @Test func a001() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(1) == 1) }
    @Test func a002() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(2) == 2) }
    @Test func a003() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(3) == 3) }
    @Test func a004() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(4) == 4) }
    @Test func a005() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(5) == 5) }
    @Test func a006() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(6) == 6) }
    @Test func a007() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(7) == 7) }
    @Test func a008() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(8) == 8) }
    @Test func a009() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(9) == 9) }
    @Test func a010() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(10) == 10) }
    @Test func a011() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(11) == 11) }
    @Test func a012() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(12) == 12) }
    @Test func a013() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(13) == 13) }
    @Test func a014() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(14) == 14) }
    @Test func a015() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(15) == 15) }
    @Test func a016() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(16) == 16) }
    @Test func a017() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(17) == 17) }
    @Test func a018() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(18) == 18) }
    @Test func a019() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(19) == 19) }
    @Test func a020() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(20) == 20) }
    @Test func a021() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(21) == 21) }
    @Test func a022() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(22) == 22) }
    @Test func a023() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(23) == 23) }
    @Test func a024() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(24) == 24) }
    @Test func a025() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(25) == 25) }
    @Test func a026() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(26) == 26) }
    @Test func a027() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(27) == 27) }
    @Test func a028() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(28) == 28) }
    @Test func a029() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(29) == 29) }
    @Test func a030() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(30) == 30) }
    @Test func a031() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(31) == 31) }
    @Test func a032() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(32) == 32) }
    @Test func a033() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(33) == 33) }
    @Test func a034() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(34) == 34) }
    @Test func a035() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(35) == 35) }
    @Test func a036() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(36) == 36) }
    @Test func a037() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(37) == 37) }
    @Test func a038() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(38) == 38) }
    @Test func a039() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(39) == 39) }
    @Test func a040() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(40) == 40) }
    @Test func a041() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(41) == 41) }
    @Test func a042() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(42) == 42) }
    @Test func a043() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(43) == 43) }
    @Test func a044() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(44) == 44) }
    @Test func a045() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(45) == 45) }
    @Test func a046() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(46) == 46) }
    @Test func a047() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(47) == 47) }
    @Test func a048() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(48) == 48) }
    @Test func a049() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(49) == 49) }
    @Test func a050() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(50) == 50) }
    @Test func a051() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(51) == 51) }
    @Test func a052() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(52) == 52) }
    @Test func a053() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(53) == 53) }
    @Test func a054() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(54) == 54) }
    @Test func a055() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(55) == 55) }
    @Test func a056() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(56) == 56) }
    @Test func a057() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(57) == 57) }
    @Test func a058() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(58) == 58) }
    @Test func a059() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(59) == 59) }
    @Test func a060() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(60) == 60) }
    @Test func a061() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(61) == 61) }
    @Test func a062() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(62) == 62) }
    @Test func a063() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(63) == 63) }
    @Test func a064() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(64) == 64) }
    @Test func a065() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(65) == 65) }
    @Test func a066() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(66) == 66) }
    @Test func a067() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(67) == 67) }
    @Test func a068() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(68) == 68) }
    @Test func a069() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(69) == 69) }
    @Test func a070() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(70) == 70) }
    @Test func a071() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(71) == 71) }
    @Test func a072() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(72) == 72) }
    @Test func a073() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(73) == 73) }
    @Test func a074() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(74) == 74) }
    @Test func a075() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(75) == 75) }
    @Test func a076() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(76) == 76) }
    @Test func a077() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(77) == 77) }
    @Test func a078() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(78) == 78) }
    @Test func a079() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(79) == 79) }
    @Test func a080() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(80) == 80) }
    @Test func a081() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(81) == 81) }
    @Test func a082() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(82) == 82) }
    @Test func a083() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(83) == 83) }
    @Test func a084() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(84) == 84) }
    @Test func a085() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(85) == 85) }
    @Test func a086() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(86) == 86) }
    @Test func a087() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(87) == 87) }
    @Test func a088() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(88) == 88) }
    @Test func a089() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(89) == 89) }
    @Test func a090() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(90) == 90) }
    @Test func a091() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(91) == 91) }
    @Test func a092() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(92) == 92) }
    @Test func a093() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(93) == 93) }
    @Test func a094() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(94) == 94) }
    @Test func a095() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(95) == 95) }
    @Test func a096() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(96) == 96) }
    @Test func a097() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(97) == 97) }
    @Test func a098() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(98) == 98) }
    @Test func a099() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(99) == 99) }
    @Test func a100() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(100) == 100) }
    @Test func a101() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(101) == 101) }
    @Test func a102() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(102) == 102) }
    @Test func a103() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(103) == 103) }
    @Test func a104() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(104) == 104) }
    @Test func a105() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(105) == 105) }
    @Test func a106() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(106) == 106) }
    @Test func a107() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(107) == 107) }
    @Test func a108() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(108) == 108) }
    @Test func a109() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(109) == 109) }
    @Test func a110() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(110) == 110) }
    @Test func a111() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(111) == 111) }
    @Test func a112() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(112) == 112) }
    @Test func a113() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(113) == 113) }
    @Test func a114() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(114) == 114) }
    @Test func a115() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(115) == 115) }
    @Test func a116() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(116) == 116) }
    @Test func a117() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(117) == 117) }
    @Test func a118() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(118) == 118) }
    @Test func a119() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(119) == 119) }
    @Test func a120() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(120) == 120) }
    @Test func a121() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(121) == 121) }
    @Test func a122() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(122) == 122) }
    @Test func a123() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(123) == 123) }
    @Test func a124() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(124) == 124) }
    @Test func a125() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(125) == 125) }
    @Test func a126() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(126) == 126) }
    @Test func a127() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(127) == 127) }
    @Test func a128() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(128) == 128) }
    @Test func a129() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(129) == 129) }
    @Test func a130() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(130) == 130) }
    @Test func a131() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(131) == 131) }
    @Test func a132() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(132) == 132) }
    @Test func a133() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(133) == 133) }
    @Test func a134() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(134) == 134) }
    @Test func a135() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(135) == 135) }
    @Test func a136() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(136) == 136) }
    @Test func a137() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(137) == 137) }
    @Test func a138() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(138) == 138) }
    @Test func a139() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(139) == 139) }
    @Test func a140() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(140) == 140) }
    @Test func a141() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(141) == 141) }
    @Test func a142() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(142) == 142) }
    @Test func a143() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(143) == 143) }
    @Test func a144() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(144) == 144) }
    @Test func a145() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(145) == 145) }
    @Test func a146() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(146) == 146) }
    @Test func a147() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(147) == 147) }
    @Test func a148() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(148) == 148) }
    @Test func a149() async throws { try await Task.sleep(for: .milliseconds(300)); #expect(id(149) == 149) }
}
@Suite struct SyncCrowd {
    @Test func s000() { Thread.sleep(forTimeInterval: 0.05); #expect(id(0) == 0) }
    @Test func s001() { Thread.sleep(forTimeInterval: 0.05); #expect(id(1) == 1) }
    @Test func s002() { Thread.sleep(forTimeInterval: 0.05); #expect(id(2) == 2) }
    @Test func s003() { Thread.sleep(forTimeInterval: 0.05); #expect(id(3) == 3) }
    @Test func s004() { Thread.sleep(forTimeInterval: 0.05); #expect(id(4) == 4) }
    @Test func s005() { Thread.sleep(forTimeInterval: 0.05); #expect(id(5) == 5) }
    @Test func s006() { Thread.sleep(forTimeInterval: 0.05); #expect(id(6) == 6) }
    @Test func s007() { Thread.sleep(forTimeInterval: 0.05); #expect(id(7) == 7) }
    @Test func s008() { Thread.sleep(forTimeInterval: 0.05); #expect(id(8) == 8) }
    @Test func s009() { Thread.sleep(forTimeInterval: 0.05); #expect(id(9) == 9) }
    @Test func s010() { Thread.sleep(forTimeInterval: 0.05); #expect(id(10) == 10) }
    @Test func s011() { Thread.sleep(forTimeInterval: 0.05); #expect(id(11) == 11) }
    @Test func s012() { Thread.sleep(forTimeInterval: 0.05); #expect(id(12) == 12) }
    @Test func s013() { Thread.sleep(forTimeInterval: 0.05); #expect(id(13) == 13) }
    @Test func s014() { Thread.sleep(forTimeInterval: 0.05); #expect(id(14) == 14) }
    @Test func s015() { Thread.sleep(forTimeInterval: 0.05); #expect(id(15) == 15) }
    @Test func s016() { Thread.sleep(forTimeInterval: 0.05); #expect(id(16) == 16) }
    @Test func s017() { Thread.sleep(forTimeInterval: 0.05); #expect(id(17) == 17) }
    @Test func s018() { Thread.sleep(forTimeInterval: 0.05); #expect(id(18) == 18) }
    @Test func s019() { Thread.sleep(forTimeInterval: 0.05); #expect(id(19) == 19) }
    @Test func s020() { Thread.sleep(forTimeInterval: 0.05); #expect(id(20) == 20) }
    @Test func s021() { Thread.sleep(forTimeInterval: 0.05); #expect(id(21) == 21) }
    @Test func s022() { Thread.sleep(forTimeInterval: 0.05); #expect(id(22) == 22) }
    @Test func s023() { Thread.sleep(forTimeInterval: 0.05); #expect(id(23) == 23) }
    @Test func s024() { Thread.sleep(forTimeInterval: 0.05); #expect(id(24) == 24) }
    @Test func s025() { Thread.sleep(forTimeInterval: 0.05); #expect(id(25) == 25) }
    @Test func s026() { Thread.sleep(forTimeInterval: 0.05); #expect(id(26) == 26) }
    @Test func s027() { Thread.sleep(forTimeInterval: 0.05); #expect(id(27) == 27) }
    @Test func s028() { Thread.sleep(forTimeInterval: 0.05); #expect(id(28) == 28) }
    @Test func s029() { Thread.sleep(forTimeInterval: 0.05); #expect(id(29) == 29) }
    @Test func s030() { Thread.sleep(forTimeInterval: 0.05); #expect(id(30) == 30) }
    @Test func s031() { Thread.sleep(forTimeInterval: 0.05); #expect(id(31) == 31) }
    @Test func s032() { Thread.sleep(forTimeInterval: 0.05); #expect(id(32) == 32) }
    @Test func s033() { Thread.sleep(forTimeInterval: 0.05); #expect(id(33) == 33) }
    @Test func s034() { Thread.sleep(forTimeInterval: 0.05); #expect(id(34) == 34) }
    @Test func s035() { Thread.sleep(forTimeInterval: 0.05); #expect(id(35) == 35) }
    @Test func s036() { Thread.sleep(forTimeInterval: 0.05); #expect(id(36) == 36) }
    @Test func s037() { Thread.sleep(forTimeInterval: 0.05); #expect(id(37) == 37) }
    @Test func s038() { Thread.sleep(forTimeInterval: 0.05); #expect(id(38) == 38) }
    @Test func s039() { Thread.sleep(forTimeInterval: 0.05); #expect(id(39) == 39) }
    @Test func s040() { Thread.sleep(forTimeInterval: 0.05); #expect(id(40) == 40) }
    @Test func s041() { Thread.sleep(forTimeInterval: 0.05); #expect(id(41) == 41) }
    @Test func s042() { Thread.sleep(forTimeInterval: 0.05); #expect(id(42) == 42) }
    @Test func s043() { Thread.sleep(forTimeInterval: 0.05); #expect(id(43) == 43) }
    @Test func s044() { Thread.sleep(forTimeInterval: 0.05); #expect(id(44) == 44) }
    @Test func s045() { Thread.sleep(forTimeInterval: 0.05); #expect(id(45) == 45) }
    @Test func s046() { Thread.sleep(forTimeInterval: 0.05); #expect(id(46) == 46) }
    @Test func s047() { Thread.sleep(forTimeInterval: 0.05); #expect(id(47) == 47) }
    @Test func s048() { Thread.sleep(forTimeInterval: 0.05); #expect(id(48) == 48) }
    @Test func s049() { Thread.sleep(forTimeInterval: 0.05); #expect(id(49) == 49) }
    @Test func s050() { Thread.sleep(forTimeInterval: 0.05); #expect(id(50) == 50) }
    @Test func s051() { Thread.sleep(forTimeInterval: 0.05); #expect(id(51) == 51) }
    @Test func s052() { Thread.sleep(forTimeInterval: 0.05); #expect(id(52) == 52) }
    @Test func s053() { Thread.sleep(forTimeInterval: 0.05); #expect(id(53) == 53) }
    @Test func s054() { Thread.sleep(forTimeInterval: 0.05); #expect(id(54) == 54) }
    @Test func s055() { Thread.sleep(forTimeInterval: 0.05); #expect(id(55) == 55) }
    @Test func s056() { Thread.sleep(forTimeInterval: 0.05); #expect(id(56) == 56) }
    @Test func s057() { Thread.sleep(forTimeInterval: 0.05); #expect(id(57) == 57) }
    @Test func s058() { Thread.sleep(forTimeInterval: 0.05); #expect(id(58) == 58) }
    @Test func s059() { Thread.sleep(forTimeInterval: 0.05); #expect(id(59) == 59) }
    @Test func s060() { Thread.sleep(forTimeInterval: 0.05); #expect(id(60) == 60) }
    @Test func s061() { Thread.sleep(forTimeInterval: 0.05); #expect(id(61) == 61) }
    @Test func s062() { Thread.sleep(forTimeInterval: 0.05); #expect(id(62) == 62) }
    @Test func s063() { Thread.sleep(forTimeInterval: 0.05); #expect(id(63) == 63) }
    @Test func s064() { Thread.sleep(forTimeInterval: 0.05); #expect(id(64) == 64) }
    @Test func s065() { Thread.sleep(forTimeInterval: 0.05); #expect(id(65) == 65) }
    @Test func s066() { Thread.sleep(forTimeInterval: 0.05); #expect(id(66) == 66) }
    @Test func s067() { Thread.sleep(forTimeInterval: 0.05); #expect(id(67) == 67) }
    @Test func s068() { Thread.sleep(forTimeInterval: 0.05); #expect(id(68) == 68) }
    @Test func s069() { Thread.sleep(forTimeInterval: 0.05); #expect(id(69) == 69) }
    @Test func s070() { Thread.sleep(forTimeInterval: 0.05); #expect(id(70) == 70) }
    @Test func s071() { Thread.sleep(forTimeInterval: 0.05); #expect(id(71) == 71) }
    @Test func s072() { Thread.sleep(forTimeInterval: 0.05); #expect(id(72) == 72) }
    @Test func s073() { Thread.sleep(forTimeInterval: 0.05); #expect(id(73) == 73) }
    @Test func s074() { Thread.sleep(forTimeInterval: 0.05); #expect(id(74) == 74) }
    @Test func s075() { Thread.sleep(forTimeInterval: 0.05); #expect(id(75) == 75) }
    @Test func s076() { Thread.sleep(forTimeInterval: 0.05); #expect(id(76) == 76) }
    @Test func s077() { Thread.sleep(forTimeInterval: 0.05); #expect(id(77) == 77) }
    @Test func s078() { Thread.sleep(forTimeInterval: 0.05); #expect(id(78) == 78) }
    @Test func s079() { Thread.sleep(forTimeInterval: 0.05); #expect(id(79) == 79) }
    @Test func s080() { Thread.sleep(forTimeInterval: 0.05); #expect(id(80) == 80) }
    @Test func s081() { Thread.sleep(forTimeInterval: 0.05); #expect(id(81) == 81) }
    @Test func s082() { Thread.sleep(forTimeInterval: 0.05); #expect(id(82) == 82) }
    @Test func s083() { Thread.sleep(forTimeInterval: 0.05); #expect(id(83) == 83) }
    @Test func s084() { Thread.sleep(forTimeInterval: 0.05); #expect(id(84) == 84) }
    @Test func s085() { Thread.sleep(forTimeInterval: 0.05); #expect(id(85) == 85) }
    @Test func s086() { Thread.sleep(forTimeInterval: 0.05); #expect(id(86) == 86) }
    @Test func s087() { Thread.sleep(forTimeInterval: 0.05); #expect(id(87) == 87) }
    @Test func s088() { Thread.sleep(forTimeInterval: 0.05); #expect(id(88) == 88) }
    @Test func s089() { Thread.sleep(forTimeInterval: 0.05); #expect(id(89) == 89) }
    @Test func s090() { Thread.sleep(forTimeInterval: 0.05); #expect(id(90) == 90) }
    @Test func s091() { Thread.sleep(forTimeInterval: 0.05); #expect(id(91) == 91) }
    @Test func s092() { Thread.sleep(forTimeInterval: 0.05); #expect(id(92) == 92) }
    @Test func s093() { Thread.sleep(forTimeInterval: 0.05); #expect(id(93) == 93) }
    @Test func s094() { Thread.sleep(forTimeInterval: 0.05); #expect(id(94) == 94) }
    @Test func s095() { Thread.sleep(forTimeInterval: 0.05); #expect(id(95) == 95) }
    @Test func s096() { Thread.sleep(forTimeInterval: 0.05); #expect(id(96) == 96) }
    @Test func s097() { Thread.sleep(forTimeInterval: 0.05); #expect(id(97) == 97) }
    @Test func s098() { Thread.sleep(forTimeInterval: 0.05); #expect(id(98) == 98) }
    @Test func s099() { Thread.sleep(forTimeInterval: 0.05); #expect(id(99) == 99) }
    @Test func s100() { Thread.sleep(forTimeInterval: 0.05); #expect(id(100) == 100) }
    @Test func s101() { Thread.sleep(forTimeInterval: 0.05); #expect(id(101) == 101) }
    @Test func s102() { Thread.sleep(forTimeInterval: 0.05); #expect(id(102) == 102) }
    @Test func s103() { Thread.sleep(forTimeInterval: 0.05); #expect(id(103) == 103) }
    @Test func s104() { Thread.sleep(forTimeInterval: 0.05); #expect(id(104) == 104) }
    @Test func s105() { Thread.sleep(forTimeInterval: 0.05); #expect(id(105) == 105) }
    @Test func s106() { Thread.sleep(forTimeInterval: 0.05); #expect(id(106) == 106) }
    @Test func s107() { Thread.sleep(forTimeInterval: 0.05); #expect(id(107) == 107) }
    @Test func s108() { Thread.sleep(forTimeInterval: 0.05); #expect(id(108) == 108) }
    @Test func s109() { Thread.sleep(forTimeInterval: 0.05); #expect(id(109) == 109) }
    @Test func s110() { Thread.sleep(forTimeInterval: 0.05); #expect(id(110) == 110) }
    @Test func s111() { Thread.sleep(forTimeInterval: 0.05); #expect(id(111) == 111) }
    @Test func s112() { Thread.sleep(forTimeInterval: 0.05); #expect(id(112) == 112) }
    @Test func s113() { Thread.sleep(forTimeInterval: 0.05); #expect(id(113) == 113) }
    @Test func s114() { Thread.sleep(forTimeInterval: 0.05); #expect(id(114) == 114) }
    @Test func s115() { Thread.sleep(forTimeInterval: 0.05); #expect(id(115) == 115) }
    @Test func s116() { Thread.sleep(forTimeInterval: 0.05); #expect(id(116) == 116) }
    @Test func s117() { Thread.sleep(forTimeInterval: 0.05); #expect(id(117) == 117) }
    @Test func s118() { Thread.sleep(forTimeInterval: 0.05); #expect(id(118) == 118) }
    @Test func s119() { Thread.sleep(forTimeInterval: 0.05); #expect(id(119) == 119) }
    @Test func s120() { Thread.sleep(forTimeInterval: 0.05); #expect(id(120) == 120) }
    @Test func s121() { Thread.sleep(forTimeInterval: 0.05); #expect(id(121) == 121) }
    @Test func s122() { Thread.sleep(forTimeInterval: 0.05); #expect(id(122) == 122) }
    @Test func s123() { Thread.sleep(forTimeInterval: 0.05); #expect(id(123) == 123) }
    @Test func s124() { Thread.sleep(forTimeInterval: 0.05); #expect(id(124) == 124) }
    @Test func s125() { Thread.sleep(forTimeInterval: 0.05); #expect(id(125) == 125) }
    @Test func s126() { Thread.sleep(forTimeInterval: 0.05); #expect(id(126) == 126) }
    @Test func s127() { Thread.sleep(forTimeInterval: 0.05); #expect(id(127) == 127) }
    @Test func s128() { Thread.sleep(forTimeInterval: 0.05); #expect(id(128) == 128) }
    @Test func s129() { Thread.sleep(forTimeInterval: 0.05); #expect(id(129) == 129) }
    @Test func s130() { Thread.sleep(forTimeInterval: 0.05); #expect(id(130) == 130) }
    @Test func s131() { Thread.sleep(forTimeInterval: 0.05); #expect(id(131) == 131) }
    @Test func s132() { Thread.sleep(forTimeInterval: 0.05); #expect(id(132) == 132) }
    @Test func s133() { Thread.sleep(forTimeInterval: 0.05); #expect(id(133) == 133) }
    @Test func s134() { Thread.sleep(forTimeInterval: 0.05); #expect(id(134) == 134) }
    @Test func s135() { Thread.sleep(forTimeInterval: 0.05); #expect(id(135) == 135) }
    @Test func s136() { Thread.sleep(forTimeInterval: 0.05); #expect(id(136) == 136) }
    @Test func s137() { Thread.sleep(forTimeInterval: 0.05); #expect(id(137) == 137) }
    @Test func s138() { Thread.sleep(forTimeInterval: 0.05); #expect(id(138) == 138) }
    @Test func s139() { Thread.sleep(forTimeInterval: 0.05); #expect(id(139) == 139) }
    @Test func s140() { Thread.sleep(forTimeInterval: 0.05); #expect(id(140) == 140) }
    @Test func s141() { Thread.sleep(forTimeInterval: 0.05); #expect(id(141) == 141) }
    @Test func s142() { Thread.sleep(forTimeInterval: 0.05); #expect(id(142) == 142) }
    @Test func s143() { Thread.sleep(forTimeInterval: 0.05); #expect(id(143) == 143) }
    @Test func s144() { Thread.sleep(forTimeInterval: 0.05); #expect(id(144) == 144) }
    @Test func s145() { Thread.sleep(forTimeInterval: 0.05); #expect(id(145) == 145) }
    @Test func s146() { Thread.sleep(forTimeInterval: 0.05); #expect(id(146) == 146) }
    @Test func s147() { Thread.sleep(forTimeInterval: 0.05); #expect(id(147) == 147) }
    @Test func s148() { Thread.sleep(forTimeInterval: 0.05); #expect(id(148) == 148) }
    @Test func s149() { Thread.sleep(forTimeInterval: 0.05); #expect(id(149) == 149) }
}
@Test func zTrap() async throws { if ProcessInfo.processInfo.environment["TRAP"] == "1" { try await Task.sleep(for: .milliseconds(100)); fatalError("planted") } }
