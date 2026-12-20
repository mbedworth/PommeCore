import XCTest
@testable import MeshCoreKit

final class LastHeardTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func contact(advert: UInt32, lastmod: UInt32) -> Contact {
        Contact(publicKey: Data(repeating: 1, count: 32), name: "R", type: .repeater,
                lastAdvert: advert, lastmod: lastmod)
    }

    func testOurRadiosClockBeatsTheSenders() {
        XCTAssertEqual(contact(advert: 1_900_000_000, lastmod: 1_799_999_000).lastHeard(now: now), 1_799_999_000)
        XCTAssertEqual(contact(advert: 1_700_000_000, lastmod: 1_799_999_000).lastHeard(now: now), 1_799_999_000)
    }

    func testAdvertTimeIsTheFallback() {
        XCTAssertEqual(contact(advert: 1_799_000_000, lastmod: 0).lastHeard(now: now), 1_799_000_000)
    }

    func testFutureTimesAreNeverBelieved() {
        XCTAssertEqual(contact(advert: 1_900_000_000, lastmod: 0).lastHeard(now: now), 0)
    }

    func testEditKeepsLastmod() {
        let frame = MeshCoreProtocol.buildAddUpdateContact(contact(advert: 5, lastmod: 1_799_999_000))
        XCTAssertEqual(frame.count, 148)
        XCTAssertEqual(Array(frame.suffix(4)), withUnsafeBytes(of: UInt32(1_799_999_000).littleEndian, Array.init))
        XCTAssertEqual(MeshCoreProtocol.buildAddUpdateContact(contact(advert: 5, lastmod: 0)).count, 144)
    }
}
