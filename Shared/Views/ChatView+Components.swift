//
//  ChatView+Components.swift
//  PommeCore
//
//  Message bubbles and shared chat components split from ChatView.swift.
//
//  Created by Michael P. Bedworth on 3/13/26.
//  Copyright © 2026 Michael P. Bedworth. All rights reserved.
//

import SwiftUI
import MeshCoreKit

// MARK: - Message Bubbles

struct MessageBubble: View {
    let message: Message
    var onQuote: ((Message) -> Void)?
    var onReact: ((Message, String) -> Void)?
    var onForward: ((Message) -> Void)?
    /// Hands the caller a prepared acknowledgement to put in the composer. The
    /// caller fills the field rather than sending, so it can still be edited —
    /// see `QuickReply`.
    var onQuickReply: ((String) -> Void)?
    /// The name to address the acknowledgement to.
    var contactDisplayName: String = ""
    @Environment(MessageStoreManager.self) private var messageStoreManager
    @State private var linkMetadata: LinkPreviewService.LinkMetadata?

    /// Parse quoted text from message. Supports both formats:
    /// MeshCore One: @[name]\n>preview..\nreply
    /// Legacy: > quoted text\nreply
    private var quotedText: String? {
        let lines = message.text.components(separatedBy: "\n")
        // MeshCore One format: @[name] on first line, >preview on second
        if let first = lines.first, first.hasPrefix("@["),
           lines.count >= 2, lines[1].hasPrefix(">") {
            return String(lines[1].dropFirst()) // drop the ">"
        }
        // Legacy format: > text
        if let first = lines.first, first.hasPrefix("> ") {
            return String(first.dropFirst(2))
        }
        return nil
    }

    private var bubbleAccessibilityLabel: String {
        var parts: [String] = []
        if let quoted = quotedText { parts.append("Quoted: \(quoted)") }
        parts.append(quotedText != nil ? replyText : message.text)
        let fmt = DateFormatter(); fmt.timeStyle = .short; fmt.dateStyle = .none
        parts.append(fmt.string(from: message.timestamp))
        parts.append(messageStatusPhrase(message))
        if !message.reactions.isEmpty { parts.append("Reactions: \(message.reactions.joined(separator: ", "))") }
        if message.isSigned { parts.append("Verified") }
        if !message.isOutgoing {
            if message.hops != nil {
                // hopCount, never the raw byte: path_len also carries the hash
                // size, so reading it whole announces "70 hops" for six.
                if let hopCount = message.hopCount, hopCount > 0 {
                    parts.append("\(hopCount) \(hopCount == 1 ? "hop" : "hops")")
                } else {
                    parts.append("Direct")
                }
            }
            if let snr = message.snr { parts.append(formatSNR(snr)) }
        }
        return parts.joined(separator: ", ")
    }

    /// The reply text (everything after the quote lines)
    private var replyText: String {
        let lines = message.text.components(separatedBy: "\n")
        // MeshCore One format: skip @[name] and >preview lines
        if let first = lines.first, first.hasPrefix("@["),
           lines.count >= 2, lines[1].hasPrefix(">") {
            return lines.dropFirst(2).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Legacy format: skip > line
        if lines.first?.hasPrefix("> ") == true {
            return lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return message.text
    }

    var body: some View {
        HStack {
            if message.isOutgoing { Spacer(minLength: 48) }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 2) {
                ZStack(alignment: message.isOutgoing ? .topLeading : .topTrailing) {
                    VStack(alignment: .leading, spacing: 4) {
                        // Quoted text block
                        if let quoted = quotedText {
                            HStack(spacing: 6) {
                                Rectangle()
                                    .fill(MeshTheme.accent.opacity(0.6))
                                    .frame(width: 2)
                                Text(quoted)
                                    .font(.caption)
                                    .foregroundStyle(MeshTheme.textOnBubble.opacity(0.7))
                                    .lineLimit(2)
                            }
                            .padding(.bottom, 2)
                            .accessibilityLabel(String(localized: "Quoted: \(quoted)"))
                        }
                        // Message text
                        linkifyMeshcoreURLs(quotedText != nil ? replyText : message.text)
                            .textSelection(.enabled)

                        // Link preview
                        if let meta = linkMetadata, meta.title != nil {
                            LinkPreviewCard(metadata: meta)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(message.isOutgoing ? MeshTheme.outgoingBubble : MeshTheme.incomingBubble)
                    .foregroundStyle(MeshTheme.textOnBubble)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(bubbleAccessibilityLabel)
                    .padding(.top, message.reactions.isEmpty ? 0 : 22)

                    if !message.reactions.isEmpty {
                        ReactionBadge(reactions: message.reactions)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    Text(message.timestamp, style: .time)
                        .font(.caption2)
                        .foregroundStyle(MeshTheme.textSecondary)

                    if message.isOutgoing {
                        deliveryIndicator
                    }

                    if !message.isOutgoing {
                        if message.hops != nil {
                            Text("\u{2022}")
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                            // hopCount decodes path_len; the raw byte also
                            // carries the hash size and is not a count.
                            if let hopCount = message.hopCount, hopCount > 0 {
                                Text(hopCountLabel(hopCount))
                                    .font(.caption2)
                                    .foregroundStyle(MeshTheme.textSecondary)
                            } else {
                                Text("direct")
                                    .font(.caption2)
                                    .foregroundStyle(MeshTheme.textSecondary)
                            }
                        }
                        if let snr = message.snr {
                            Text("\u{2022}")
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                            Text(formatSNR(snr))
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                        }
                    }

                    if message.isSigned {
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.caption2)
                            Text("Verified")
                                .font(.caption2)
                        }
                        .foregroundStyle(MeshTheme.connected)
                    }
                }
                .padding(.horizontal, 4)
                .accessibilityHidden(true)

                MessageRetryButton(message: message)
            }
            .contentShape(Rectangle())
            .contextMenu {
                if !message.isOutgoing, let onQuickReply {
                    Button {
                        onQuickReply(QuickReply.text(
                            replyingTo: message,
                            address: QuickReply.address(senderName: message.senderName,
                                                        displayName: contactDisplayName,
                                                        isChannel: false)
                        ))
                    } label: {
                        Label("Quick Reply", systemImage: "checkmark.bubble")
                    }
                }
                Button {
                    onQuote?(message)
                } label: {
                    Label("Quote", systemImage: "text.quote")
                }
                // Quick reactions
                Menu {
                    ForEach(["👍", "❤️", "😂", "😮", "😢", "🙏"], id: \.self) { emoji in
                        Button(emoji) { onReact?(message, emoji) }
                    }
                } label: {
                    Label("React", systemImage: "face.smiling")
                }
                Button {
                    copyToClipboard(message.text)
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                }
                Button {
                    onForward?(message)
                } label: {
                    Label("Forward", systemImage: "arrowshape.turn.up.right")
                }
                if message.isOutgoing && message.status == .failed {
                    Button {
                        messageStoreManager.retryMessage(message)
                    } label: {
                        Label("Retry Send", systemImage: "arrow.clockwise")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    messageStoreManager.deleteMessage(message, in: message.contactKeyHash)
                } label: {
                    Label("Delete Message", systemImage: "trash")
                }
            }

            if !message.isOutgoing { Spacer(minLength: 48) }
        }
        .task(id: message.id) {
            guard linkMetadata == nil, let url = firstHTTPURL(in: message.text) else { return }
            linkMetadata = await LinkPreviewService.shared.fetchMetadata(for: url)
        }
    }

    /// Shared detector — NSDataDetector init is expensive; never create per-render.
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Extract the first http/https URL from message text.
    private func firstHTTPURL(in text: String) -> URL? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = Self.linkDetector?.firstMatch(in: text, range: range),
              let url = match.url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    @ViewBuilder
    private var deliveryIndicator: some View {
        MessageStatusIndicator(message: message)
    }
}

/// The one place a message status becomes words.
///
/// Used by `MessageStatusIndicator` for its accessibility label and by the
/// bubble's spoken summary, so what VoiceOver says can never disagree with
/// what the icon claims — they are the same sentence.
func messageStatusPhrase(_ message: Message) -> String {
    switch message.status {
    case .sending: return String(localized: "Sending")
    case .sent: return String(localized: "Sent")
    case .repeated: return String(localized: "Sent, repeated by mesh")
    case .retrying: return String(localized: "Retrying, attempt \(message.attempt + 1) of 3")
    case .flooding: return String(localized: "Flooding mesh network")
    case .delivered:
        if let rtt = message.roundTripMs, rtt > 0 {
            return String(localized: "Delivered, round trip \(String(format: "%.1f", Double(rtt) / 1000.0)) seconds")
        }
        return String(localized: "Delivered")
    case .failed: return String(localized: "Not delivered")
    }
}

/// The one place a failed message offers to be sent again.
///
/// There were two copies and one absence. The direct-message bubble had this
/// button *and* a "Retry Send" context-menu item; the room bubble had the button
/// only; `ChannelMessageBubble` had neither, so a failed channel message could
/// not be retried at all — the text had to be typed again.
///
/// It stayed invisible because a channel message with no transport used to claim
/// `.sent`. `.failed` was unreachable from a dropped frame, so the missing retry
/// never appeared. Fixing the status (Critical Rule 6) is what exposed it: an
/// honest failure state is only useful if there is something the user can do
/// about it. Found on hardware 2026-10-30, by turning Bluetooth off and
/// long-pressing the message that failed.
///
/// Renders nothing unless the message actually failed, so a caller can place it
/// unconditionally and no bubble can forget the `.failed` case again.
struct MessageRetryButton: View {
    let message: Message
    @Environment(MessageStoreManager.self) private var messageStoreManager

    var body: some View {
        if message.status == .failed {
            Button {
                messageStoreManager.retryMessage(message)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                    Text("Tap to retry")
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(MeshTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(MeshTheme.surfaceLight)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel("Message not delivered")
            .accessibilityHint("Tap to resend")
        }
    }
}

/// The one place a message status becomes an icon.
///
/// There were two. This one was exhaustive and correct; the channel bubble had
/// its own three-case copy ending in `default:`, which drew a plain checkmark
/// for everything it had not thought about — including `.failed`. So a channel
/// message sent with Bluetooth off was marked failed by the model, exactly as
/// Critical Rule 6 requires, and then displayed a confident tick. The rule was
/// honoured in the data and broken in the view, which is the only place the
/// user can see it.
///
/// **No `default:`.** The switch is exhaustive so that adding a status breaks
/// the build here rather than silently rendering as something else.
struct MessageStatusIndicator: View {
    let message: Message

    var body: some View {
        indicator
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(messageStatusPhrase(message))
    }

    @ViewBuilder
    private var indicator: some View {
        switch message.status {
        case .sending:
            Image(systemName: "clock")
                .font(.caption2)
                .foregroundStyle(MeshTheme.textSecondary)
        case .sent, .repeated:
            Image(systemName: "checkmark")
                .font(.caption2)
                .foregroundStyle(MeshTheme.textSecondary)
        case .retrying:
            HStack(spacing: 2) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.statusWarn)
                Text("Retrying (\(message.attempt + 1)/3)...")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.statusWarn)
            }
            .accessibilityElement(children: .ignore)
        case .flooding:
            HStack(spacing: 2) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.statusWarn)
                Text("Flooding...")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.statusWarn)
            }
            .accessibilityElement(children: .ignore)
        case .delivered:
            HStack(spacing: 2) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.accent)
                if let rtt = message.roundTripMs, rtt > 0 {
                    Text("\u{2022}")
                        .font(.caption2)
                        .foregroundStyle(MeshTheme.accent)
                        .accessibilityHidden(true)
                    Text(String(format: "%.1fs", Double(rtt) / 1000.0))
                        .font(.caption2)
                        .foregroundStyle(MeshTheme.accent)
                }
            }
        case .failed:
            HStack(spacing: 2) {
                Image(systemName: "exclamationmark.circle")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.disconnected)
                Text("Not delivered")
                    .font(.caption2)
                    .foregroundStyle(MeshTheme.disconnected)
            }
        }
    }
}

struct ChannelMessageBubble: View {
    let message: Message
    @Environment(ContactStore.self) private var contactStore
    @Environment(DeviceConfig.self) private var deviceConfig
    @Environment(MessageStoreManager.self) private var messageStoreManager

    private var highlightedText: Text {
        if message.text.contains("meshcore://") {
            return linkifyMeshcoreURLs(message.text)
        }
        return highlightMentions(in: message.text, myName: deviceConfig.deviceName)
    }

    var body: some View {
        HStack {
            if message.isOutgoing { Spacer(minLength: 48) }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 2) {
                if !message.isOutgoing, let sender = message.senderName, !sender.isEmpty {
                    Text(contactStore.channelSenderDisplayName(sender))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MeshTheme.accent)
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                }

                ZStack(alignment: message.isOutgoing ? .topLeading : .topTrailing) {
                    highlightedText
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(message.isOutgoing ? MeshTheme.outgoingBubble : MeshTheme.incomingBubble)
                        .foregroundStyle(MeshTheme.textOnBubble)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .padding(.top, message.reactions.isEmpty ? 0 : 22)

                    if !message.reactions.isEmpty {
                        ReactionBadge(reactions: message.reactions)
                    }
                }

                HStack(spacing: 4) {
                    Text(message.timestamp, style: .time)
                        .font(.caption2)
                        .foregroundStyle(MeshTheme.textSecondary)

                    if message.isOutgoing {
                        MessageStatusIndicator(message: message)
                    }

                    if !message.isOutgoing {
                        if message.hops != nil {
                            Text("\u{2022}")
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                                .accessibilityHidden(true)
                            // hopCount decodes path_len; the raw byte also
                            // carries the hash size and is not a count.
                            if let hopCount = message.hopCount, hopCount > 0 {
                                Text(hopCountLabel(hopCount))
                                    .font(.caption2)
                                    .foregroundStyle(MeshTheme.textSecondary)
                            } else {
                                Text("direct")
                                    .font(.caption2)
                                    .foregroundStyle(MeshTheme.textSecondary)
                            }
                        }
                        if let snr = message.snr {
                            Text("\u{2022}")
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                                .accessibilityHidden(true)
                            Text(formatSNR(snr))
                                .font(.caption2)
                                .foregroundStyle(MeshTheme.textSecondary)
                        }
                    }

                    if message.isSigned {
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.caption2)
                            Text("Verified")
                                .font(.caption2)
                        }
                        .foregroundStyle(MeshTheme.connected)
                    }
                }
                .padding(.horizontal, 4)

                // This bubble had no retry at all — not a button, not a menu
                // item — while the direct-message bubble had both and the room
                // bubble had the button. A failed channel message could only be
                // recovered by retyping it.
                MessageRetryButton(message: message)
            }
            .accessibilityElement(children: .combine)
            .contentShape(Rectangle())
            .contextMenu {
                Button {
                    copyToClipboard(message.text)
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                }
                // Long-press is where all the options live (design principle 1),
                // and the direct-message bubble has offered this for some time.
                if message.isOutgoing && message.status == .failed {
                    Button {
                        messageStoreManager.retryMessage(message)
                    } label: {
                        Label("Retry Send", systemImage: "arrow.clockwise")
                    }
                }
                if !message.isOutgoing, let sender = message.senderName, !sender.isEmpty {
                    Button {
                        NotificationCenter.default.post(
                            name: .insertQuickReply,
                            object: QuickReply.text(
                                replyingTo: message,
                                address: QuickReply.address(senderName: sender,
                                                            displayName: sender,
                                                            isChannel: true),
                                maxBytes: MessageText.channelMaxBytes(senderName: deviceConfig.deviceName)
                            )
                        )
                    } label: {
                        Label("Quick Reply", systemImage: "checkmark.bubble")
                    }
                    // Channel reactions (MeshCore One format: emoji@[senderName]\nhash)
                    Menu {
                        ForEach(["👍", "❤️", "😂", "😮", "😢", "🙏"], id: \.self) { emoji in
                            Button(emoji) {
                                let hash = messageStoreManager.reactionHash(for: message)
                                let reactionText = "\(emoji)@[\(sender)]\n\(hash)"
                                if let chIdx = message.channelIndex {
                                    messageStoreManager.sendChannelMessage(reactionText, channelIndex: chIdx)
                                }
                                messageStoreManager.addReactionLocal(emoji, to: message)
                            }
                        }
                    } label: {
                        Label("React", systemImage: "face.smiling")
                    }
                    Button {
                        NotificationCenter.default.post(name: .insertMention, object: sender)
                    } label: {
                        Label("@\(sender)", systemImage: "at")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    messageStoreManager.deleteMessage(message, in: message.contactKeyHash)
                } label: {
                    Label("Delete Message", systemImage: "trash")
                }
            }

            if !message.isOutgoing { Spacer(minLength: 48) }
        }
    }
}

// MARK: - Reaction Badge

private struct ReactionBadge: View {
    let reactions: [String]
    @ScaledMetric private var circleSize: CGFloat = 34
    @ScaledMetric private var fontSize: CGFloat = 19

    var body: some View {
        HStack(spacing: 4) {
            ForEach(reactions, id: \.self) { emoji in
                ZStack {
                    Circle()
                        .fill(.regularMaterial)
                        .shadow(color: MeshTheme.shade(0.18), radius: 3, y: 1)
                    Text(emoji)
                        .font(.system(size: fontSize))
                }
                .frame(width: circleSize, height: circleSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Reactions: \(reactions.joined(separator: ", "))"))
    }
}

// MARK: - Date Separator

struct DateSeparator: View {
    let date: Date

    var body: some View {
        HStack {
            VStack { Divider() }
            Text(formattedDate(date))
                .font(.caption2)
                .foregroundStyle(MeshTheme.textSecondary)
                .padding(.horizontal, 8)
            VStack { Divider() }
        }
        .padding(.vertical, 4)
    }

    private func formattedDate(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

/// Highlight @mentions in message text. Own name gets a stronger highlight.
func highlightMentions(in text: String, myName: String) -> Text {
    let pattern = "@(\\w+)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
        return Text(text)
    }
    let nsText = text as NSString
    let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
    guard !matches.isEmpty else { return Text(text) }

    var result = Text("")
    var lastEnd = 0
    for match in matches {
        let range = match.range
        // Text before the match
        if range.location > lastEnd {
            let prefix = nsText.substring(with: NSRange(location: lastEnd, length: range.location - lastEnd))
            result = result + Text(prefix)
        }
        let mention = nsText.substring(with: range)
        let mentionName = nsText.substring(with: match.range(at: 1))
        let isMe = mentionName.localizedCaseInsensitiveCompare(myName) == .orderedSame
        result = result + Text(mention)
            .foregroundColor(isMe ? MeshTheme.statusWarn : MeshTheme.accent)
            .bold()
        lastEnd = range.location + range.length
    }
    if lastEnd < nsText.length {
        result = result + Text(nsText.substring(from: lastEnd))
    }
    return result
}

#if os(iOS)
struct ShareSheetView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

/// Make meshcore:// URLs in text tappable as links.
func linkifyMeshcoreURLs(_ text: String) -> Text {
    // Check for location pin: "📍 lat, lon"
    if text.contains("\u{1F4CD}"),
       let regex = try? NSRegularExpression(pattern: "\u{1F4CD}\\s*(-?\\d+\\.\\d+),\\s*(-?\\d+\\.\\d+)"),
       let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
       let latRange = Range(match.range(at: 1), in: text),
       let lonRange = Range(match.range(at: 2), in: text),
       let lat = Double(text[latRange]),
       let lon = Double(text[lonRange]),
       let mapsURL = URL(string: "https://maps.apple.com/?ll=\(lat),\(lon)&q=Shared%20Location") {
        var attr = AttributedString(text)
        if let emojiRange = text.range(of: "\u{1F4CD}"),
           let fullRange = attr.range(of: String(text[emojiRange.lowerBound...])) {
            attr[fullRange].link = mapsURL
            attr[fullRange].foregroundColor = MeshTheme.linkInBubble
            attr[fullRange].underlineStyle = .single
        }
        return Text(attr)
    }

    // Check for meshcore:// URL
    guard let range = text.range(of: "meshcore://", options: .caseInsensitive) else {
        return Text(text)
    }
    var endIdx = range.upperBound
    while endIdx < text.endIndex && !text[endIdx].isWhitespace {
        endIdx = text.index(after: endIdx)
    }
    let before = String(text[text.startIndex..<range.lowerBound])
    let urlString = String(text[range.lowerBound..<endIdx])
    let after = String(text[endIdx...])

    if let url = URL(string: urlString) {
        var linked = AttributedString(urlString)
        linked.link = url
        linked.foregroundColor = MeshTheme.linkInBubble
        linked.underlineStyle = .single
        return Text(before) + Text(linked) + Text(after)
    }
    return Text(text)
}

struct UnreadDivider: View {
    var body: some View {
        HStack {
            VStack { Divider().background(MeshTheme.accent) }
            Text("New Messages")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(MeshTheme.accent)
                .padding(.horizontal, 8)
            VStack { Divider().background(MeshTheme.accent) }
        }
        .padding(.vertical, 4)
    }
}

/// Returns true if two dates fall on different calendar days.
func isDifferentDay(_ a: Date, _ b: Date) -> Bool {
    !Calendar.current.isDate(a, inSameDayAs: b)
}

// MARK: - Contact Notes Sheet

struct ContactNotesSheet: View {
    let contact: Contact
    @Environment(ContactStore.self) private var contactStore
    @Environment(\.dismiss) private var dismiss
    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Notes") {
                    TextEditor(text: $noteText)
                        .frame(minHeight: 120)
                        .font(.body)
                }
            }
            .navigationTitle("Notes for \(contactStore.displayName(for: contact))")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        contactStore.setNote(noteText, for: contact)
                        dismiss()
                    }
                }
            }
            .onAppear {
                noteText = contactStore.note(for: contact)
            }
        }
    }
}

// MARK: - Channel Detail Sheet

struct ChannelDetailSheet: View {
    let channelIndex: UInt8
    let channelName: String
    @Binding var notifyMode: String
    @Environment(ChannelStore.self) private var channelStore
    @Environment(\.dismiss) private var dismiss
    @State private var showRemoveConfirm = false

    private var channel: MeshChannel? {
        channelStore.channels.first { $0.index == channelIndex }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Channel Info") {
                    LabeledContent("Name", value: channelName)
                    LabeledContent("Index", value: "\(channelIndex)")
                    if let ch = channel {
                        // `LabeledContent(_:value:)` takes a plain `String`, so
                        // these have to be resolved through the catalog here —
                        // a bare literal in a `value:` is never localized.
                        // The keys are spelled out because `Type`, `Public` and
                        // `Private` generate Swift symbols too close to
                        // reserved words, which the archive step rejects. The
                        // English the user sees is the catalog's `en` value.
                        LabeledContent("Channel type", value: ch.channelType == .publicChannel
                                       ? String(localized: "Channel type: public")
                                       : ch.channelType == .hashChannel
                                       ? String(localized: "Channel type: hashtag")
                                       : String(localized: "Channel type: private"))
                        LabeledContent("Secret", value: ch.secret.map {
                            String(localized: "Set (\($0.count) bytes)")
                        } ?? String(localized: "None"))
                    }
                }

                Section("Notifications") {
                    Picker("Mode", selection: $notifyMode) {
                        Text("All").tag("all")
                        Text("Mentions").tag("mentions")
                        Text("Muted").tag("muted")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: notifyMode) { _, mode in
                        if let notifyMode = ChannelStore.ChannelNotifyMode(rawValue: mode) {
                            channelStore.setChannelNotifyMode(notifyMode, forIndex: channelIndex)
                        }
                    }
                }

                if channelIndex > 0 {
                    Section {
                        Button(role: .destructive) {
                            showRemoveConfirm = true
                        } label: {
                            Label("Leave Channel", systemImage: "xmark.circle")
                        }
                    }
                }
            }
            .navigationTitle(channelName)
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Leave Channel?", isPresented: $showRemoveConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Leave", role: .destructive) {
                    channelStore.setChannel(index: channelIndex, name: "", secret: nil)
                    dismiss()
                }
            } message: {
                Text("Messages in this channel will be deleted from your device.")
            }
        }
        .meshTheme()
    }
}

// MARK: - Forward Contact Picker

struct ForwardContactPicker: View {
    let onSelect: (Contact) -> Void
    @Environment(ContactStore.self) private var contactStore
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var filteredContacts: [Contact] {
        let chatContacts = contactStore.contacts.filter { $0.type == .chat }
        if search.isEmpty { return chatContacts }
        return chatContacts.filter {
            contactStore.displayName(for: $0).localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            List(filteredContacts) { contact in
                Button {
                    onSelect(contact)
                } label: {
                    HStack(spacing: 10) {
                        StatusIndicator(
                            symbolName: contactStore.contactStatusSymbol(for: contact),
                            color: contactStore.contactStatusColor(for: contact),
                            label: contactStore.contactStatusLabel(for: contact),
                            size: 8
                        )
                        Text(contactStore.displayName(for: contact))
                            .foregroundStyle(MeshTheme.textPrimary)
                    }
                }
                .listRowBackground(MeshTheme.surface)
            }
            .meshTheme()
            .searchable(text: $search, prompt: "Search contacts")
            .navigationTitle("Forward To")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS) || targetEnvironment(macCatalyst)
        .frame(minWidth: 300, minHeight: 400)
        #endif
    }
}

// MARK: - Link Preview Card

struct LinkPreviewCard: View {
    let metadata: LinkPreviewService.LinkMetadata

    var body: some View {
        Link(destination: metadata.url) {
            VStack(alignment: .leading, spacing: 4) {
                if let imageURL = metadata.imageURL {
                    AsyncImage(url: imageURL) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxHeight: 120)
                            .clipped()
                    } placeholder: {
                        Color.clear.frame(height: 0)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let title = metadata.title {
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MeshTheme.textOnBubble)
                            .lineLimit(2)
                    }
                    if let desc = metadata.description {
                        Text(desc)
                            .font(.caption2)
                            .foregroundStyle(MeshTheme.textOnBubble.opacity(0.7))
                            .lineLimit(2)
                    }
                    if let site = metadata.siteName {
                        Text(site)
                            .font(.caption2)
                            .foregroundStyle(MeshTheme.accent)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: 240)
            .background(MeshTheme.shade(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}
