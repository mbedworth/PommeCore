//
//  LastHeardTests.swift
//  PommeCoreTests
//
//  Hearing from a contact must not rewrite the sender's advert time, which goes
//  back to the radio on the next edit.
//
//  Copyright © 2026 Michael P. Bedworth and contributors. All rights reserved.
//

import XCTest
import MeshCoreKit
@testable import PommeCore

@MainActor
final class LastHeardTests: XCTestCase {
    func testTouchLeavesTheAdvertTimeAlone() {
        let store = ContactStore()
        let contact = Contact(publicKey: Data(repeating: 7, count: 32), name: "R", type: .repeater,
                              lastAdvert: 1_700_000_000)
        store.contacts = [contact]

        store.touchContact(publicKeyPrefix: contact.publicKeyPrefix)

        XCTAssertEqual(store.contacts[0].lastAdvert, 1_700_000_000)
        XCTAssertGreaterThan(store.contacts[0].lastmod, 1_700_000_000)
    }
}
