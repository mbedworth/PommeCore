//
//  DiscoverResponse.swift
//  MeshCoreKit
//
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import Foundation

/// A node's answer to a discover request, as carried in PUSH_CODE_CONTROL_DATA.
/// Layout: 0x90|node_type(1) snr_x4(int8) tag(uint32) public_key(8 or 32)
public struct DiscoverResponse: Equatable, Sendable {
    public let type: ContactType
    /// How well the responder heard the request, in dB times four.
    public let requestSNRTimes4: Int8
    public let tag: UInt32
    public let publicKey: Data

    public init?(payload: Data) {
        let bytes = [UInt8](payload)
        guard bytes.count >= 14, bytes[0] & 0xF0 == 0x90 else { return nil }
        type = ContactType(rawValue: bytes[0] & 0x0F) ?? .unknown
        requestSNRTimes4 = Int8(bitPattern: bytes[1])
        tag = bytes[2..<6].reversed().reduce(0) { $0 << 8 | UInt32($1) }
        publicKey = Data(bytes[6..<min(bytes.count, 38)])
    }
}
