//
//  DismissedContacts.swift
//  MeshCoreKit
//
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import Foundation

/// Suggested contacts the user has turned down.
///
/// The radio never stored them, so it offers them again with every advert. A
/// dismissal expires so that a node turned down by mistake can come back.
public struct DismissedContacts: Equatable, Sendable {
    public static let lifetime: TimeInterval = 30 * 24 * 60 * 60

    /// Hex public key to the time it was dismissed, since 1970.
    public private(set) var entries: [String: TimeInterval]

    public init(entries: [String: TimeInterval] = [:]) {
        self.entries = entries
    }

    public func contains(_ publicKey: Data, now: Date = Date()) -> Bool {
        guard let dismissed = entries[publicKey.hexCompact] else { return false }
        return now.timeIntervalSince1970 - dismissed < Self.lifetime
    }

    public mutating func insert(_ publicKeys: [Data], now: Date = Date()) {
        entries = entries.filter { now.timeIntervalSince1970 - $0.value < Self.lifetime }
        for key in publicKeys { entries[key.hexCompact] = now.timeIntervalSince1970 }
    }

    public mutating func remove(_ publicKey: Data) {
        entries[publicKey.hexCompact] = nil
    }
}
