//
//  PendingContactTests.swift
//  PommeCoreTests
//
//  A suggested contact is one the radio has announced and not stored, so
//  accepting has to write it and dismissing must write nothing.
//
//  Copyright © 2026 Michael P. Bedworth and contributors. All rights reserved.
//

import XCTest
import MeshCoreKit
@testable import PommeCore

@MainActor
final class PendingContactTests: XCTestCase {
    private func contact() -> Contact {
        Contact(publicKey: Data((0..<32).map { _ in UInt8.random(in: 0...255) }),
                name: "Suggested", type: .chat)
    }

    func testAcceptWritesTheContactToTheRadio() {
        let store = ContactStore()
        var sent: [Data] = []
        store.sendCommand = { frame, _ in sent.append(frame) }
        let suggested = contact()
        store.handleNewAdvert(suggested, isInBackground: false)

        store.acceptPendingContact(store.pendingNewContacts[0])

        XCTAssertEqual(sent.first?.first, 0x09)  // CMD_ADD_UPDATE_CONTACT
        XCTAssertTrue(store.pendingNewContacts.isEmpty)
    }

    func testDismissSendsNothingAndStaysDismissed() {
        let store = ContactStore()
        var sent: [Data] = []
        store.sendCommand = { frame, _ in sent.append(frame) }
        let suggested = contact()
        store.handleNewAdvert(suggested, isInBackground: false)

        store.rejectAllPendingContacts()
        store.handleNewAdvert(suggested, isInBackground: false)

        XCTAssertTrue(sent.isEmpty)
        XCTAssertTrue(store.pendingNewContacts.isEmpty)
    }
}
