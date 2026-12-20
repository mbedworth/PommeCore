import XCTest
@testable import MeshCoreKit

final class DiscoverTests: XCTestCase {
    func testDiscoverRequestMatchesFirmwareLayout() {
        let frame = MeshCoreProtocol.buildSendDiscover(tag: 0x0403_0201)
        XCTAssertEqual([UInt8](frame), [0x37, 0x80, 0x1E, 0x01, 0x02, 0x03, 0x04])
    }

    func testDiscoverResponseIsParsed() {
        let key = [UInt8](repeating: 0xAB, count: 32)
        let response = DiscoverResponse(payload: Data([0x92, 0xF8, 0x01, 0x02, 0x03, 0x04] + key))
        XCTAssertEqual(response?.type, .repeater)
        XCTAssertEqual(response?.requestSNRTimes4, -8)
        XCTAssertEqual(response?.tag, 0x0403_0201)
        XCTAssertEqual(response?.publicKey, Data(key))
    }

    func testOtherControlDataIsNotADiscoverResponse() {
        XCTAssertNil(DiscoverResponse(payload: Data([0x80, 0x1E, 1, 2, 3, 4])))
        XCTAssertNil(DiscoverResponse(payload: Data([0x92, 0x00, 1, 2, 3, 4, 5])))
    }

    func testControlDataPayloadStartsAfterPathLength() {
        let frame = Data([0x8E, 0x10, 0xC4, 0x02, 0x92, 0x00, 0x01])
        guard case .controlData(_, _, _, let payload) = FrameParser.parse(frame) else {
            return XCTFail("expected controlData")
        }
        XCTAssertEqual([UInt8](payload), [0x92, 0x00, 0x01])
    }
}
