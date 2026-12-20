import XCTest
@testable import MeshCoreKit

final class PushFrameTests: XCTestCase {
    func testChannelDataIsRecognised() {
        guard case .channelData = FrameParser.parse(Data([0x1B, 0, 0, 0, 1, 0xFF, 0, 0, 0])) else {
            return XCTFail("expected channelData")
        }
    }

    func testEnvironmentTelemetryBitsAreWritten() {
        let frame = MeshCoreProtocol.buildSetOtherParams(
            manualAddContacts: 0, telemetryBase: 1, telemetryLocation: 1,
            advertLocPolicy: 0, multiACK: 0, telemetryEnvironment: 1)
        XCTAssertEqual([UInt8](frame)[2], 0x15)
    }
}
