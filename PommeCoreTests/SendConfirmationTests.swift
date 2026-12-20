//
//  SendConfirmationTests.swift
//  PommeCoreTests
//
//  Copyright © 2026 Michael P. Bedworth and contributors. All rights reserved.
//

import XCTest
import MeshCoreKit
@testable import PommeCore

@MainActor
final class SendConfirmationTests: XCTestCase {
    private func contact() -> Contact {
        Contact(publicKey: Data((0..<32).map { _ in UInt8.random(in: 0...255) }),
                name: "Peer", type: .chat)
    }

    /// A ping answers SENT too. It must not be taken for the waiting message.
    func testOnlyTheMatchingCodeMarksAMessageSent() {
        let store = MessageStoreManager()
        let selfKey = Data(repeating: 9, count: 32)
        store.radioPublicKeyHexProvider = { selfKey.hexCompact }
        var frames: [Data] = []
        store.sendCommand = { frame, _ in frames.append(frame); return true }
        let peer = contact()
        store.sendTextMessage("hello", to: peer)
        let code = ExpectedACK.code(forTextFrame: frames[0], senderPublicKey: selfKey)!

        store.handleSentResponse(expectedACK: code &+ 1, suggestedTimeoutMs: 5000)
        XCTAssertEqual(store.messagesByContact[peer.publicKeyPrefix]?.last?.status, .sending)

        store.handleSentResponse(expectedACK: code, suggestedTimeoutMs: 5000)
        XCTAssertEqual(store.messagesByContact[peer.publicKeyPrefix]?.last?.status, .sent)
    }
}
