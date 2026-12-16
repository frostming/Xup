import XCTest
@testable import Xup

/// 菜单栏面板：同一软件装了多个版本时，只显示最高的已装版本，其余折叠成 "+N"。
final class PanelFormatTests: XCTestCase {
    func testSingleVersionIsShownAsIs() {
        let v = XupFormat.compactInstalled("1.4.0")
        XCTAssertEqual(v.version, "1.4.0")
        XCTAssertEqual(v.extra, 0)
    }

    func testMultipleVersionsKeepHighestAndCountOthers() {
        let v = XupFormat.compactInstalled("2.101.0, 2.103.3, 2.105.0")
        XCTAssertEqual(v.version, "2.105.0")
        XCTAssertEqual(v.extra, 2)
    }

    func testHighestIsComparedNumericallyNotByOrder() {
        let v = XupFormat.compactInstalled("0.12.10, 0.12.9_1")
        XCTAssertEqual(v.version, "0.12.10")
        XCTAssertEqual(v.extra, 1)
    }

    func testBlankPartsAreIgnored() {
        let v = XupFormat.compactInstalled(" 1.0 , ,")
        XCTAssertEqual(v.version, "1.0")
        XCTAssertEqual(v.extra, 0)
    }

    /// 性质：结果版本必在输入中，且不低于任何一个输入版本；extra = 个数 - 1。
    func testPropertyHighestOfRandomLists() {
        var rng = SeededGenerator(seed: 42)
        for _ in 0..<500 {
            let count = Int.random(in: 1...5, using: &rng)
            let versions = (0..<count).map { _ in
                (0..<Int.random(in: 1...3, using: &rng)).map { _ in String(Int.random(in: 0...120, using: &rng)) }.joined(separator: ".")
            }
            let v = XupFormat.compactInstalled(versions.joined(separator: ", "))
            XCTAssertTrue(versions.contains(v.version))
            XCTAssertEqual(v.extra, count - 1)
            for other in versions {
                XCTAssertNotEqual(other.compare(v.version, options: .numeric), .orderedDescending, "\(versions)")
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}
