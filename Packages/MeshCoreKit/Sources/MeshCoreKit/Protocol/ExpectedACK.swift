//
//  ExpectedACK.swift
//  MeshCoreKit
//
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import CryptoKit
import Foundation

public enum ExpectedACK {
    /// The code the radio will quote in RESP_CODE_SENT for a plain direct message,
    /// worked out from the frame itself (`BaseChatMesh::composeMsgPacket`).
    ///
    /// Every request that leaves the radio answers SENT, so this is what tells a
    /// message's answer from a ping's or a status request's.
    public static func code(forTextFrame frame: Data, senderPublicKey: Data) -> UInt32? {
        // code(1) txt_type(1) attempt(1) timestamp(4) recipient(6) text
        let bytes = [UInt8](frame)
        guard bytes.count >= 13, bytes[0] == MeshCoreCommand.sendTextMessage.rawValue,
              bytes[1] == 0, senderPublicKey.count == 32 else { return nil }
        var input = Data(bytes[3..<7])
        input.append(bytes[2] & 3)
        input.append(contentsOf: bytes[13...])
        input.append(senderPublicKey)
        return SHA256.hash(data: input).prefix(4).reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }
}
