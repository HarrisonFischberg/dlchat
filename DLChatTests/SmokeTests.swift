import XCTest
@testable import DLChat

final class SmokeTests: XCTestCase {
    func testSampleWordCountGrowsWithText() {
        XCTAssertEqual(Mock.wordCount(for: ""), 0)
        XCTAssertLessThan(Mock.wordCount(for: "yes"), Mock.wordCount(for: "generator is out of fuel can you spare five gallons"))
    }
}
