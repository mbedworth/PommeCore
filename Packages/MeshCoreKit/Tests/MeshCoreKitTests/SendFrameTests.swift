import CryptoKit
import XCTest
@testable import MeshCoreKit

final class SendFrameTests: XCTestCase {
    func testExpectedACKFollowsTheFirmwareRecipe() {
        let key = Data(repeating: 7, count: 32)
        let frame = MeshCoreProtocol.buildSendTextMessage(
            text: "hi", recipientKeyHash: Data(repeating: 1, count: 6),
            attempt: 2, timestamp: Date(timeIntervalSince1970: 0x0403_0201))
        let input = Data([1, 2, 3, 4, 2]) + Data("hi".utf8) + key
        let expected = SHA256.hash(data: input).prefix(4).reversed().reduce(0) { $0 << 8 | UInt32($1) }
        XCTAssertEqual(ExpectedACK.code(forTextFrame: frame, senderPublicKey: key), expected)
    }

    func testChannelLimitLeavesRoomForTheSenderName() {
        XCTAssertEqual(MessageText.channelMaxBytes(senderName: "Michael"), 151)
    }
}
