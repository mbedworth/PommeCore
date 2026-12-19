//
//  FirmwareBoardMatch.swift
//  MeshCoreKit
//
//  Which release file belongs to the connected radio.
//
//  Copyright © 2026 Michael P. Bedworth and contributors. All rights reserved.
//

import Foundation

public enum FirmwareBoardMatch {

    /// Boards whose release file is not named after what the radio calls itself.
    /// Both sides are normalized.
    private static let aliases = [
        "heltecmeshpocket": "meshpocket",  // "Heltec MeshPocket" ships as Mesh_pocket_…
    ]

    private static func normalized(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The board to pre-select, or nil when none can be named with confidence.
    ///
    /// Aliases and exact names come first, and an aliased radio never falls
    /// through to the substring guess: "Heltec MeshPocket" is a prefix of the
    /// V2 board, which takes different firmware.
    public static func suggestedBoard(manufacturer: String, boards: [String]) -> String? {
        let wanted = normalized(manufacturer)
        guard !wanted.isEmpty else { return nil }
        if let alias = aliases[wanted] {
            return boards.first { normalized($0) == alias }
        }
        if let exact = boards.first(where: { normalized($0) == wanted }) {
            return exact
        }
        let lower = manufacturer.lowercased()
        return boards.first {
            let board = $0.lowercased()
            return lower.contains(board) || board.contains(lower)
        }
    }
}
