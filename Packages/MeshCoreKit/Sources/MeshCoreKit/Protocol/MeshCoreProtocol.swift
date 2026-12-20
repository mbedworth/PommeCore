//
//  MeshCoreProtocol.swift
//  MeshCoreKit
//
//  Frame builders for all CMD_ commands sent to the radio.
//
//  Created by Michael P. Bedworth on 3/13/26.
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import CryptoKit
import Foundation

/// Encodes MeshCore protocol command frames for transmission to the device.
public enum MeshCoreProtocol {

    // MARK: - Connection & Query

    /// Supported companion protocol version sent with DeviceQuery.
    /// MUST be >= 3 for V3 message format (0x10/0x11 with SNR + reserved bytes).
    /// Version 1-2 uses legacy format (0x07/0x08) which lacks SNR and has different layout.
    public static let supportedProtocolVersion: UInt8 = 3

    /// CMD_APP_START (code 1) — initialize connection, returns SELF_INFO.
    /// Format: [cmd, appVer, 6×reserved, appName..., 0x00]
    public static func buildAppStart(appName: String = "PommeCore") -> Data {
        var frame = Data([MeshCoreCommand.appStart.rawValue])
        frame.append(supportedProtocolVersion)       // appVer
        frame.append(Data(repeating: 0, count: 6))   // 6 reserved bytes
        if let nameData = appName.data(using: .utf8) {
            frame.append(nameData)
        }
        frame.append(0x00) // null terminator
        return frame
    }

    /// CMD_DEVICE_QUERY (code 22) — request device info.
    /// Format: [cmd, appTargetVer]
    public static func buildDeviceQuery() -> Data {
        Data([MeshCoreCommand.deviceQuery.rawValue, supportedProtocolVersion])
    }

    /// CMD_GET_BATT_AND_STORAGE (code 20).
    public static func buildGetBattAndStorage() -> Data {
        Data([MeshCoreCommand.getBattAndStorage.rawValue])
    }

    // MARK: - Contacts & Messages

    /// CMD_GET_CONTACTS (code 4). Pass `since` for incremental sync (only contacts modified after).
    public static func buildGetContacts(since: UInt32 = 0) -> Data {
        var frame = Data([MeshCoreCommand.getContacts.rawValue])
        if since > 0 {
            appendUInt32(&frame, since)
        }
        return frame
    }

    /// CMD_ADD_UPDATE_CONTACT (code 9) — update a contact on the device.
    /// Frame: code(1) pub_key(32) type(1) flags(1) out_path_len(1) out_path(64) adv_name(32) last_advert(4) adv_lat(4) adv_lon(4)
    /// ALL fields must be populated from the existing contact to avoid zeroing data on the device.
    public static func buildAddUpdateContact(
        publicKey: Data,
        type: UInt8,
        flags: UInt8,
        outPathLen: Int8,
        outPath: Data,
        advName: String,
        lastAdvert: UInt32,
        latitude: Int32,
        longitude: Int32,
        lastmod: UInt32 = 0
    ) -> Data {
        var frame = Data([MeshCoreCommand.addUpdateContact.rawValue])
        // Full 32-byte public key
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        // type byte
        frame.append(type)
        // flags byte
        frame.append(flags)
        // out_path_len (signed byte)
        frame.append(UInt8(bitPattern: outPathLen))
        // out_path: 64 bytes
        var pathField = Data(repeating: 0, count: 64)
        let pathLen = min(outPath.count, 64)
        if pathLen > 0 {
            pathField.replaceSubrange(0..<pathLen, with: outPath.prefix(pathLen))
        }
        frame.append(pathField)
        // adv_name: 32 bytes null-padded
        var nameField = Data(repeating: 0, count: 32)
        if let nameData = advName.data(using: .utf8) {
            let len = min(nameData.count, channelNameMaxBytes)
            nameField.replaceSubrange(0..<len, with: nameData.prefix(len))
        }
        frame.append(nameField)
        // last_advert: uint32 LE
        appendUInt32(&frame, lastAdvert)
        // adv_lat: int32 LE
        var lat = latitude
        frame.append(Data(bytes: &lat, count: 4))
        // adv_lon: int32 LE
        var lon = longitude
        frame.append(Data(bytes: &lon, count: 4))
        // Optional lastmod. Without it the radio stamps its own clock, which
        // would make every edit look like the contact had just been heard.
        if lastmod >= 1_000_000_000 {
            appendUInt32(&frame, lastmod)
        }
        return frame
    }

    /// CMD_SYNC_NEXT_MESSAGE (code 10) — pull next queued message from device.
    public static func buildSyncNextMessage() -> Data {
        Data([MeshCoreCommand.syncNextMessage.rawValue])
    }

    /// CMD_SEND_TXT_MSG (code 2).
    /// Frame: code(1) txt_type(1) attempt(1) sender_timestamp(uint32) pubkey_prefix(6) text(varchar)
    /// txt_type: 0 = plain text, 1 = CLI data (for remote management)
    public static func buildSendTextMessage(text: String, recipientKeyHash: Data, txtType: UInt8 = 0, attempt: UInt8 = 0, timestamp: Date = Date()) -> Data {
        var frame = Data([MeshCoreCommand.sendTextMessage.rawValue])
        frame.append(txtType)
        frame.append(attempt)
        appendUInt32(&frame, timestamp.epochUInt32)
        // pubkey_prefix: first 6 bytes of recipient's public key hash
        frame.append(recipientKeyHash.prefix(6))
        // Truncating the String, not the Data: cutting bytes splits characters.
        if let textData = text.truncated(toUTF8Bytes: MessageText.maxBytes).data(using: .utf8) {
            frame.append(textData)
        }
        return frame
    }

    /// CMD_SEND_CHANNEL_TXT_MSG (code 3).
    /// Frame: code(1) txt_type(1) channel_idx(1) sender_timestamp(uint32) text(varchar)
    public static func buildSendChannelMessage(text: String, channelIndex: UInt8 = 0, txtType: UInt8 = 0) -> Data {
        var frame = Data([MeshCoreCommand.sendChannelMessage.rawValue])
        frame.append(txtType)
        frame.append(channelIndex)
        appendUInt32(&frame, Date().epochUInt32)
        if let textData = text.truncated(toUTF8Bytes: MessageText.maxBytes).data(using: .utf8) {
            frame.append(textData)
        }
        return frame
    }

    /// CMD_RUN_CLI_COMMAND (code 66) — run a command on the connected radio's own
    /// CLI over the binary link. Firmware 1.18.0+.
    ///
    /// Frame: `code(1)` + command text (no null terminator — the firmware reads
    /// to the end of the frame and terminates it itself).
    ///
    /// Returns `nil` for a command the firmware would reject out of hand: it
    /// requires `len >= 3`, so the command text must be at least two bytes.
    /// Building an under-length frame only to have the radio answer with an
    /// error wastes a round trip and reads, at the call site, exactly like an
    /// unsupported-firmware answer.
    public static func buildRunCLICommand(_ command: String) -> Data? {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let textData = trimmed.data(using: .utf8), textData.count >= 2 else { return nil }
        var frame = Data([MeshCoreCommand.runCLICommand.rawValue])
        frame.append(textData)
        return frame
    }

    // MARK: - Remote Management

    /// CMD_SEND_LOGIN (code 26) — login to a remote device (repeater/room server).
    /// Frame: code(1) pub_key(32) password(varchar, null-terminated, max 15 bytes)
    public static func buildSendLogin(recipientPublicKey: Data, password: String) -> Data {
        var frame = Data([MeshCoreCommand.sendLogin.rawValue])
        // Full 32-byte public key required (not the 6-byte prefix)
        var key = recipientPublicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        if let pwData = password.data(using: .utf8) {
            frame.append(pwData.prefix(15)) // max 15 bytes
        }
        frame.append(0x00) // null terminator
        return frame
    }

    /// CMD_SEND_STATUS_REQ (code 27) — request status from a remote device.
    /// Frame: code(1) pub_key(32)
    public static func buildSendStatusReq(recipientPublicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.sendStatusReq.rawValue])
        var key = recipientPublicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// Send a CLI command to a remote device as txt_type=1 (TXT_TYPE_CLI_DATA).
    public static func buildSendCLICommand(command: String, recipientKeyHash: Data) -> Data {
        buildSendTextMessage(text: command, recipientKeyHash: recipientKeyHash, txtType: 1)
    }

    // MARK: - Contact Management

    /// CMD_REMOVE_CONTACT (code 15) — remove a contact by 32-byte public key.
    public static func buildRemoveContact(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.removeContact.rawValue])
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_RESET_PATH (code 13) — reset outbound path for a contact.
    public static func buildResetPath(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.resetPath.rawValue])
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_SHARE_CONTACT (code 16) — zero-hop share a contact's advert on the mesh.
    public static func buildShareContact(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.shareContact.rawValue])
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_EXPORT_CONTACT (code 17) — export a contact as a meshcore:// URL.
    public static func buildExportContact(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.exportContact.rawValue])
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_IMPORT_CONTACT (code 18). The radio wants the advert packet itself, so
    /// the hex in the `meshcore://` link is decoded here. Nil if it is not hex.
    public static func buildImportContact(url: String) -> Data? {
        guard let packet = contactLinkPacket(url) else { return nil }
        return Data([MeshCoreCommand.importContact.rawValue]) + packet
    }

    public static func contactLinkPacket(_ url: String) -> Data? {
        let scheme = "meshcore://"
        guard url.lowercased().hasPrefix(scheme) else { return nil }
        let hex = Array(url.dropFirst(scheme.count).utf8)
        guard !hex.isEmpty, hex.count % 2 == 0 else { return nil }
        var packet = Data()
        for i in stride(from: 0, to: hex.count, by: 2) {
            guard let byte = UInt8(String(decoding: hex[i...i + 1], as: UTF8.self), radix: 16) else { return nil }
            packet.append(byte)
        }
        return packet
    }

    /// The sender's public key inside an advert packet.
    /// Layout: header(1) [transport codes(4)] path_len(1) path public_key(32) …
    public static func advertPublicKey(_ packet: Data) -> Data? {
        let bytes = [UInt8](packet)
        guard let header = bytes.first else { return nil }
        let route = header & 0x03
        var offset = (route == 0 || route == 3) ? 5 : 1
        guard offset < bytes.count else { return nil }
        let pathLen = bytes[offset]
        offset += 1 + Int(pathLen & 0x3F) * (Int(pathLen >> 6) + 1)
        guard offset + 32 <= bytes.count else { return nil }
        return Data(bytes[offset..<offset + 32])
    }

    // MARK: - Channels

    /// CMD_GET_CHANNEL (code 31) — request channel info by index.
    /// Frame: code(1) channel_idx(1)
    public static func buildGetChannel(index: UInt8) -> Data {
        Data([MeshCoreCommand.getChannel.rawValue, index])
    }

    /// CMD_SET_CHANNEL (code 32) — add or update a channel.
    /// Frame: code(1) channel_idx(1) channel_name(32 null-padded) secret(32 null-padded)
    /// Length of a channel PSK in bytes.
    ///
    /// Critical rule 8: the CMD_SET_CHANNEL name field is 32 bytes but the
    /// secret is 16, not 32. Named here so callers validating an untrusted
    /// key check against the protocol rather than a copied literal.
    public static let channelSecretLength = 16

    /// Usable bytes of a channel name, excluding the null terminator in the
    /// 32-byte name field.
    public static let channelNameMaxBytes = 31

    public static func buildSetChannel(index: UInt8, name: String, secret: Data? = nil) -> Data {
        var frame = Data([MeshCoreCommand.setChannel.rawValue])
        frame.append(index)
        // channel_name: 32 bytes null-padded
        var nameField = Data(repeating: 0, count: 32)
        if let nameData = name.data(using: .utf8) {
            let len = min(nameData.count, 31)
            nameField.replaceSubrange(0..<len, with: nameData.prefix(len))
        }
        frame.append(nameField)
        // secret/PSK: 16 bytes (128-bit key, matching meshcore.js format)
        var secretField = Data(repeating: 0, count: channelSecretLength)
        if let secret, !secret.isEmpty {
            let len = min(secret.count, channelSecretLength)
            secretField.replaceSubrange(0..<len, with: secret.prefix(len))
        }
        frame.append(secretField)
        return frame
    }

    // MARK: - Identity & Advertising

    /// CMD_SET_ADVERT_NAME (code 8).
    public static func buildSetAdvertName(_ name: String) -> Data {
        var frame = Data([MeshCoreCommand.setAdvertName.rawValue])
        if let nameData = name.data(using: .utf8) {
            frame.append(nameData)
        }
        frame.append(0x00) // null terminator
        return frame
    }

    /// CMD_ADD_UPDATE_CONTACT (code 9) for an existing `Contact`.
    ///
    /// The one place a `Contact` is turned back into a frame, so the field
    /// order and the guarded coordinate conversion cannot drift between the
    /// callers that put contacts onto a radio — restoring a backup, applying a
    /// configuration profile, and updating flags.
    public static func buildAddUpdateContact(_ contact: Contact) -> Data {
        buildAddUpdateContact(
            publicKey: contact.publicKey,
            type: contact.type.rawValue,
            flags: contact.flags,
            outPathLen: contact.outPathLen,
            outPath: contact.outPath,
            advName: contact.name,
            lastAdvert: contact.lastAdvert,
            latitude: microDegrees(contact.latitude),
            longitude: microDegrees(contact.longitude),
            lastmod: contact.lastmod
        )
    }

    /// Degrees to the protocol's micro-degree `Int32`.
    ///
    /// Every frame carrying a position needs this, and the obvious
    /// `Int32(degrees * 1_000_000)` traps on NaN, infinity, or anything beyond
    /// `Int32` — turning a bad coordinate into a crash. Coordinates reach these
    /// builders from text fields, location services and persisted files, none
    /// of which are guaranteed to be sane, so the conversion clamps to zero
    /// (the protocol's "no position") instead.
    public static func microDegrees(_ degrees: Double) -> Int32 {
        guard degrees.isFinite else { return 0 }
        let scaled = (degrees * 1_000_000).rounded()
        guard scaled >= Double(Int32.min), scaled <= Double(Int32.max) else { return 0 }
        return Int32(scaled)
    }

    /// CMD_SET_ADVERT_LATLON (code 14). Lat/lon encoded as int32 × 1,000,000.
    public static func buildSetAdvertLatLon(latitude: Double, longitude: Double) -> Data {
        var frame = Data([MeshCoreCommand.setAdvertLatLon.rawValue])
        appendInt32(&frame, microDegrees(latitude))
        appendInt32(&frame, microDegrees(longitude))
        return frame
    }

    /// CMD_SEND_SELF_ADVERT (code 7). advertType: 0=zero-hop, 1=flood.
    public static func buildSendSelfAdvert(advertType: UInt8 = 0) -> Data {
        Data([MeshCoreCommand.sendSelfAdvert.rawValue, advertType])
    }

    // MARK: - Radio Configuration

    /// CMD_SET_RADIO_PARAMS (code 11).
    public static func buildSetRadioParams(
        frequency: UInt32,
        bandwidth: UInt32,
        spreadingFactor: UInt8,
        codingRate: UInt8,
        repeatMode: Bool = false
    ) -> Data {
        var frame = Data([MeshCoreCommand.setRadioParams.rawValue])
        appendUInt32(&frame, frequency)
        appendUInt32(&frame, bandwidth)
        frame.append(spreadingFactor)
        frame.append(codingRate)
        frame.append(repeatMode ? 1 : 0)
        return frame
    }

    /// CMD_SET_RADIO_TX_POWER (code 12).
    public static func buildSetRadioTXPower(_ power: UInt8) -> Data {
        Data([MeshCoreCommand.setRadioTXPower.rawValue, power])
    }

    // MARK: - Tuning Parameters

    /// CMD_SET_TUNING_PARAMS (code 21).
    /// Frame: code(1) rx_delay_base(uint32 LE, *1000) airtime_factor(uint32 LE, *1000) padding(2 bytes zero)
    /// NOTE: Only rx_delay and airtime_factor are in this command. Flood max hops is set via CLI.
    public static func buildSetTuningParams(rxDelayBase: UInt32, airtimeFactor: UInt32) -> Data {
        var frame = Data([MeshCoreCommand.setTuningParams.rawValue])
        appendUInt32(&frame, rxDelayBase)
        appendUInt32(&frame, airtimeFactor)
        frame.append(0x00) // padding
        frame.append(0x00) // padding
        return frame
    }

    /// CMD_GET_TUNING_PARAMS (code 43).
    public static func buildGetTuningParams() -> Data {
        Data([MeshCoreCommand.getTuningParams.rawValue])
    }

    // MARK: - Privacy & Security

    /// CMD_SET_OTHER_PARAMS (code 38).
    /// Packs: manualAddContacts, telemetryMode, advertLocPolicy, multiACK.
    public static func buildSetOtherParams(
        manualAddContacts: UInt8,
        telemetryBase: UInt8,
        telemetryLocation: UInt8,
        advertLocPolicy: UInt8,
        multiACK: UInt8,
        telemetryEnvironment: UInt8 = 0
    ) -> Data {
        var frame = Data([MeshCoreCommand.setOtherParams.rawValue])
        frame.append(manualAddContacts)
        let telemetryByte = (telemetryBase & 0x03) | ((telemetryLocation & 0x03) << 2) | ((telemetryEnvironment & 0x03) << 4)
        frame.append(telemetryByte)
        frame.append(advertLocPolicy)
        frame.append(multiACK)
        return frame
    }

    /// CMD_SET_DEVICE_PIN (code 37).
    public static func buildSetDevicePIN(_ pin: UInt32) -> Data {
        var frame = Data([MeshCoreCommand.setDevicePIN.rawValue])
        appendUInt32(&frame, pin)
        return frame
    }

    // MARK: - Time

    /// CMD_GET_DEVICE_TIME (code 5).
    public static func buildGetDeviceTime() -> Data {
        Data([MeshCoreCommand.getDeviceTime.rawValue])
    }

    /// CMD_SET_DEVICE_TIME (code 6).
    public static func buildSetDeviceTime(epochSeconds: UInt32) -> Data {
        var frame = Data([MeshCoreCommand.setDeviceTime.rawValue])
        appendUInt32(&frame, epochSeconds)
        return frame
    }

    // MARK: - Custom Variables

    /// CMD_GET_CUSTOM_VARS (code 40).
    public static func buildGetCustomVars() -> Data {
        Data([MeshCoreCommand.getCustomVars.rawValue])
    }

    /// CMD_SET_CUSTOM_VAR (code 41). Format: "name:value\0"
    public static func buildSetCustomVar(name: String, value: String) -> Data {
        var frame = Data([MeshCoreCommand.setCustomVar.rawValue])
        if let payload = "\(name):\(value)".data(using: .utf8) {
            frame.append(payload)
        }
        frame.append(0x00)
        return frame
    }

    // MARK: - Statistics

    /// CMD_GET_STATS (code 56). subType: 0=core, 1=radio, 2=packets.
    public static func buildGetStats(subType: UInt8) -> Data {
        Data([MeshCoreCommand.getStats.rawValue, subType])
    }

    /// CMD_SET_AUTOADD_CONFIG (code 58).
    /// Bitmask: 0x01 = replace oldest when full, 0x02 = chat users, 0x04 = repeaters,
    /// 0x08 = room servers, 0x10 = sensors. The type bits count only while manual
    /// add is on; with it off the radio adds every type.
    public static func buildSetAutoAddConfig(bitmask: UInt8) -> Data {
        Data([MeshCoreCommand.setAutoAddConfig.rawValue, bitmask])
    }

    /// CMD_GET_AUTOADD_CONFIG (code 59) — read current auto-add config.
    /// Separate command from SET (58). Sending SET with no payload corrupts device config!
    public static func buildGetAutoAddConfig() -> Data {
        Data([MeshCoreCommand.getAutoAddConfig.rawValue])
    }

    // MARK: - Default Flood Scope (firmware 1.15.0+)

    /// CMD_GET_DEFAULT_FLOOD_SCOPE (code 64) — request current default flood scope region name.
    public static func buildGetDefaultFloodScope() -> Data {
        Data([MeshCoreCommand.getDefaultFloodScope.rawValue])
    }

    /// CMD_SET_DEFAULT_FLOOD_SCOPE (code 63).
    /// Frame: code(1) name(31, zero-padded) key(16); the code alone clears it.
    ///
    /// A shorter frame also clears it and answers OK, so there is no partial form.
    /// A public region's key is the first 16 bytes of SHA-256 of `#name`. A private
    /// (`$`) region's key cannot be derived, so this returns nil for one, as it
    /// does for a name over 30 bytes.
    public static func buildSetDefaultFloodScope(name: String) -> Data? {
        var frame = Data([MeshCoreCommand.setDefaultFloodScope.rawValue])
        let bare = name.hasPrefix("#") ? String(name.dropFirst()) : name
        if bare.isEmpty { return frame }
        let bytes = Data(bare.utf8)
        guard !bare.hasPrefix("$"), bytes.count <= 30 else { return nil }
        frame.append(bytes)
        frame.append(Data(repeating: 0, count: 31 - bytes.count))
        frame.append(contentsOf: SHA256.hash(data: Data("#\(bare)".utf8)).prefix(16))
        return frame
    }

    // MARK: - Discovery & Diagnostics

    /// CMD_SEND_PATH_DISCOVERY_REQ (code 52 / 0x34) — flood path discovery to a contact.
    /// Frame: code(1) reserved(1) pub_key(32)
    /// Firmware floods a telemetry request, then sends PUSH_CODE_PATH_DISCOVERY_RESPONSE (0x8D) with bidirectional path.
    public static func buildSendPathDiscoveryReq(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.sendPathDiscoveryReq.rawValue, 0x00])
        var key = publicKey.prefix(32)
        if key.count < 32 { key.append(Data(repeating: 0, count: 32 - key.count)) }
        frame.append(key)
        return frame
    }

    /// CMD_SEND_CONTROL_DATA (code 55) carrying a node discover request.
    /// Frame: code(1) 0x80(1) type_filter(1) tag(uint32)
    ///
    /// The companion only accepts control data whose first byte has the high bit
    /// set, and a responder ignores a request shorter than these six bytes. The
    /// low bit of that byte is left clear, which asks for whole public keys.
    /// `typeFilter` has one bit per advert type (chat 1, repeater 2, room 3,
    /// sensor 4). Only zero-hop neighbours hear it.
    public static func buildSendDiscover(tag: UInt32, typeFilter: UInt8 = 0x1E) -> Data {
        var frame = Data([MeshCoreCommand.sendControlData.rawValue, 0x80, typeFilter])
        appendUInt32(&frame, tag)
        return frame
    }

    /// CMD_SEND_TRACE_PATH (code 36) — trace route to a contact.
    /// Frame: code(1) tag(uint32) auth_code(uint32) flags(1) path(hop hashes)
    /// The path field contains the 6-byte hop hashes from the contact's out_path.
    public static func buildSendTracePath(outPath: Data, tag: UInt32? = nil, flags: UInt8 = 0) -> Data {
        var frame = Data([MeshCoreCommand.sendTracePath.rawValue])
        let traceTag = tag ?? UInt32.random(in: 0..<UInt32.max)
        appendUInt32(&frame, traceTag)
        appendUInt32(&frame, 0) // auth_code
        frame.append(flags)
        frame.append(outPath)
        return frame
    }

    /// CMD_SEND_TELEMETRY_REQ (code 39) — request telemetry from a sensor contact.
    /// Frame: code(1) reserved(3) pub_key(32)
    public static func buildSendTelemetryReq(recipientPublicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.sendTelemetryReq.rawValue])
        frame.append(Data(repeating: 0, count: 3)) // reserved
        var key = recipientPublicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_GET_ADVERT_PATH (code 42) — get last known path to a contact.
    /// Frame: code(1) reserved(1) pub_key(32) = 34 bytes total
    public static func buildGetAdvertPath(publicKey: Data) -> Data {
        var frame = Data([MeshCoreCommand.getAdvertPath.rawValue])
        frame.append(0x00) // reserved byte
        var key = publicKey.prefix(32)
        if key.count < 32 {
            key.append(Data(repeating: 0, count: 32 - key.count))
        }
        frame.append(key)
        return frame
    }

    /// CMD_GET_ALLOWED_REPEAT_FREQ (code 60).
    public static func buildGetAllowedRepeatFreq() -> Data {
        Data([MeshCoreCommand.getAllowedRepeatFreq.rawValue])
    }

    // MARK: - Raw & Binary

    /// CMD_SEND_RAW_DATA (code 0x19) — transmit a raw LoRa payload with an optional routing path.
    /// Frame: code(1) payload(N) path(M)
    public static func buildSendRawData(payload: Data, path: Data = Data()) -> Data {
        var frame = Data([MeshCoreCommand.sendRawData.rawValue])
        frame.append(payload)
        frame.append(path)
        return frame
    }

    /// CMD_SEND_BINARY_REQ (code 0x32) — send a binary request to the device.
    /// The device responds with RESP_CODE_SENT(0x06) containing a TAG, then fires
    /// PUSH_CODE_BINARY_RESPONSE(0x8C) with that TAG when the response is ready.
    /// Frame: code(1) payload(N)
    public static func buildSendBinaryReq(_ payload: Data) -> Data {
        var frame = Data([MeshCoreCommand.sendBinaryReq.rawValue])
        frame.append(payload)
        return frame
    }

    // MARK: - Danger Zone

    /// CMD_REBOOT (code 19).
    public static func buildReboot() -> Data {
        var frame = Data([MeshCoreCommand.reboot.rawValue])
        frame.append(contentsOf: "reboot".utf8)
        return frame
    }

    /// CMD_FACTORY_RESET (code 51).
    public static func buildFactoryReset() -> Data {
        var frame = Data([MeshCoreCommand.factoryReset.rawValue])
        frame.append(contentsOf: "reset".utf8)
        return frame
    }

    // MARK: - Signing (Device-Side Ed25519)

    /// CMD_SIGN_START (code 0x21) — initialize device signing session.
    /// Response: RESP_CODE_SIGN_START (0x13) with max buffer length.
    public static func buildSignStart() -> Data {
        Data([MeshCoreCommand.signStart.rawValue])
    }

    /// CMD_SIGN_DATA (code 0x22) — send a chunk of data to sign.
    /// BLE max chunk: 120 bytes per frame. Send multiple frames for larger data.
    public static func buildSignData(chunk: Data) -> Data {
        var frame = Data([MeshCoreCommand.signData.rawValue])
        frame.append(chunk)
        return frame
    }

    /// CMD_SIGN_FINISH (code 0x23) — finalize and get Ed25519 signature.
    /// Response: RESP_CODE_SIGNATURE (0x14) with 64-byte signature.
    public static func buildSignFinish() -> Data {
        Data([MeshCoreCommand.signFinish.rawValue])
    }

    // MARK: - Helpers

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 4))
    }

    private static func appendInt32(_ data: inout Data, _ value: Int32) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 4))
    }
}
