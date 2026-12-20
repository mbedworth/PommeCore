import XCTest
@testable import MeshCoreKit

final class RouteTests: XCTestCase {
    private func contact(_ pathLen: UInt8, _ path: [UInt8], type: ContactType = .chat) -> Contact {
        Contact(publicKey: Data(repeating: 0xEE, count: 32), name: "n", type: type,
                outPathLen: Int8(bitPattern: pathLen), outPath: Data(path))
    }

    func testThreeByteHashesAreARouteNotUnknown() {
        let routed = contact(0x82, [1, 2, 3, 4, 5, 6])
        XCTAssertTrue(routed.isRouted)
        XCTAssertEqual(routed.pathHashes, [Data([1, 2, 3]), Data([4, 5, 6])])
        XCTAssertFalse(contact(0xFF, []).hasKnownPath)
        XCTAssertTrue(contact(0x40, []).isDirect)
    }

    func testTraceGoesOutAndBack() {
        XCTAssertEqual(TracePath(to: contact(2, [0xA, 0xB]))?.path, Data([0xA, 0xB, 0xA]))
        XCTAssertEqual(TracePath(to: contact(0, [], type: .repeater))?.path, Data([0xEE]))
        XCTAssertNil(TracePath(to: contact(0, [])))
        let wide = TracePath(to: contact(0x81, [1, 2, 3]))
        XCTAssertEqual(wide?.flags, 1)
        XCTAssertEqual(wide?.path, Data([1, 2]))
    }

    func testTraceResultIsReadByHashWidth() {
        let frame = Data([0x89, 0, 2, 1, 9, 0, 0, 0, 0, 0, 0, 0, 0xAA, 0xBB, 40, 0xF8])
        guard case .traceData(let result) = FrameParser.parse(frame) else { return XCTFail("expected traceData") }
        XCTAssertEqual(result.hops.map(\.nodeHash), [Data([0xAA, 0xBB]), Data()])
        XCTAssertEqual(result.hops.map(\.snr), [10, -2])
    }

    func testAdvertPathLengthIsDecoded() {
        let frame = Data([0x16, 1, 0, 0, 0, 0x42, 1, 2, 3, 4])
        guard case .advertPath(let info) = FrameParser.parse(frame) else { return XCTFail("expected advertPath") }
        XCTAssertEqual(info.hopCount, 2)
        XCTAssertEqual(info.pathHashes, [Data([1, 2]), Data([3, 4])])
    }
}
