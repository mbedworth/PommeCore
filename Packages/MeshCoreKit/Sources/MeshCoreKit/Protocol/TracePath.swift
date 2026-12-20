//
//  TracePath.swift
//  MeshCoreKit
//
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import Foundation

public extension Contact {
    /// `outPathLen` packs a hop count and a hash size, so its sign means nothing:
    /// three- and four-byte hashes set the high bit. Only 0xFF is "unknown".
    var hasKnownPath: Bool { UInt8(bitPattern: outPathLen) != PathLen.unknown }
    var pathHopCount: Int { PathLen.hopCount(UInt8(bitPattern: outPathLen)) ?? 0 }
    var pathHashSize: Int { hasKnownPath ? PathLen.hashSize(UInt8(bitPattern: outPathLen)) : 1 }
    var isDirect: Bool { hasKnownPath && pathHopCount == 0 }
    var isRouted: Bool { hasKnownPath && pathHopCount > 0 }

    /// The stored route, one hash per hop.
    var pathHashes: [Data] {
        guard isRouted else { return [] }
        let size = pathHashSize
        let bytes = [UInt8](outPath)
        return (0..<pathHopCount).compactMap {
            ($0 + 1) * size <= bytes.count ? Data(bytes[$0 * size..<($0 + 1) * size]) : nil
        }
    }
}

/// The route a trace takes. Its result is heard only at the end of the path, so
/// it has to lead back to us: out to the far end and home by the same repeaters.
public struct TracePath: Equatable, Sendable {
    /// Bytes per hash, as a power of two.
    public let flags: UInt8
    public let path: Data

    /// Nil when there is no repeater to go through.
    public init?(to contact: Contact) {
        guard contact.hasKnownPath else { return nil }
        // Traces come in 1, 2 and 4 byte hashes. A shorter prefix of a three
        // byte hash still names the same node.
        let size = contact.pathHashSize == 3 ? 2 : contact.pathHashSize
        let out = contact.pathHashes.map { Data($0.prefix(size)) }
        let route: [Data]
        if contact.type == .repeater {
            route = out + [Data(contact.publicKey.prefix(size))] + out.reversed()
        } else {
            guard !out.isEmpty else { return nil }
            route = out + out.dropLast().reversed()
        }
        flags = size == 1 ? 0 : size == 2 ? 1 : 2
        path = route.reduce(Data(), +)
    }
}
