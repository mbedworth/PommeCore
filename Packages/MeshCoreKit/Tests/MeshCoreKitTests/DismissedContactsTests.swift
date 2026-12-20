import XCTest
@testable import MeshCoreKit

final class DismissedContactsTests: XCTestCase {
    func testDismissalLastsThenExpires() {
        let key = Data([1, 2, 3])
        let start = Date(timeIntervalSince1970: 1_000_000)
        var dismissed = DismissedContacts()
        dismissed.insert([key], now: start)
        XCTAssertTrue(dismissed.contains(key, now: start.addingTimeInterval(DismissedContacts.lifetime - 1)))
        XCTAssertFalse(dismissed.contains(key, now: start.addingTimeInterval(DismissedContacts.lifetime)))
        dismissed.remove(key)
        XCTAssertFalse(dismissed.contains(key, now: start))
    }
}
