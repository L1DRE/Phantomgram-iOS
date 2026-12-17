import Foundation
import Postbox

private let phantomTrackingParameterNames: Set<String> = [
    "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "yclid", "ysclid", "msclkid", "twclid", "ttclid",
    "igshid", "igsh", "mc_cid", "mc_eid", "_hsenc", "_hsmi", "hsctatracking", "vero_id", "oly_enc_id", "oly_anon_id",
    "s_cid", "ref_src", "ref_url", "mkt_tok", "_openstat", "srsltid"
]

private func phantomIsTrackingParameter(name: String, host: String) -> Bool {
    if name.hasPrefix("utm_") || phantomTrackingParameterNames.contains(name) {
        return true
    }
    // Share identifiers that mean something else on other sites.
    if name == "si" {
        return host.hasSuffix("youtube.com") || host.hasSuffix("youtu.be") || host.hasSuffix("spotify.com")
    }
    if name == "s" || name == "t" {
        return host == "x.com" || host == "twitter.com" || host.hasSuffix(".x.com") || host.hasSuffix(".twitter.com")
    }
    return false
}

/// The link without tracking parameters; everything else is left exactly as written.
public func phantomLinkWithoutTracking(_ link: String) -> String {
    guard let queryStart = link.firstIndex(of: "?") else {
        return link
    }
    let base = link[..<queryStart]
    var query = link[link.index(after: queryStart)...]
    var fragment = ""
    if let fragmentStart = query.firstIndex(of: "#") {
        fragment = String(query[fragmentStart...])
        query = query[..<fragmentStart]
    }

    var host = String(base).lowercased()
    if let schemeEnd = host.range(of: "://") {
        host = String(host[schemeEnd.upperBound...])
    }
    if let pathStart = host.firstIndex(of: "/") {
        host = String(host[..<pathStart])
    }

    let parameters = query.split(separator: "&", omittingEmptySubsequences: true)
    let kept = parameters.filter { parameter in
        let name = parameter.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first.flatMap { String($0).lowercased() } ?? ""
        return !phantomIsTrackingParameter(name: name, host: host)
    }
    if kept.count == parameters.count {
        return link
    }
    var result = String(base)
    if !kept.isEmpty {
        result += "?" + kept.joined(separator: "&")
    }
    result += fragment
    return result
}

private let phantomLinkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

/// Removes tracking parameters from every link in the text and moves the entities accordingly
/// (entity ranges are UTF-16 offsets, as NSString's are).
func phantomTextWithoutLinkTracking(text: String, entities: [MessageTextEntity]) -> (String, [MessageTextEntity])? {
    guard let detector = phantomLinkDetector, text.contains("?") else {
        return nil
    }
    let mutableText = NSMutableString(string: text)
    var entities = entities
    var changed = false
    let matches = detector.matches(in: text, options: [], range: NSRange(location: 0, length: mutableText.length))
    for match in matches.reversed() {
        guard let scheme = match.url?.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            continue
        }
        let link = mutableText.substring(with: match.range)
        let cleaned = phantomLinkWithoutTracking(link)
        if cleaned == link {
            continue
        }
        let delta = (cleaned as NSString).length - match.range.length
        let end = match.range.location + match.range.length
        mutableText.replaceCharacters(in: match.range, with: cleaned)
        for i in 0 ..< entities.count {
            var lower = entities[i].range.lowerBound
            var upper = entities[i].range.upperBound
            if lower >= end {
                lower += delta
                upper += delta
            } else if upper >= end {
                upper = max(lower, upper + delta)
            } else if upper > match.range.location + (cleaned as NSString).length {
                // Ended inside the part that was cut off.
                upper = max(lower, match.range.location + (cleaned as NSString).length)
            }
            entities[i].range = lower ..< upper
        }
        changed = true
    }
    if !changed {
        return nil
    }
    return (mutableText as String, entities.filter { !$0.range.isEmpty })
}

/// Applied to everything the user sends: link cleaning and "no link previews".
func phantomPreparedOutgoingMessages(_ messages: [EnqueueMessage]) -> [EnqueueMessage] {
    let stripTracking = PhantomSettings.stripLinkTracking
    let disablePreviews = PhantomSettings.disableLinkPreviews
    if !stripTracking && !disablePreviews {
        return messages
    }
    return messages.map { message -> EnqueueMessage in
        guard case let .message(originalText, originalAttributes, inlineStickers, originalMediaReference, threadId, replyToMessageId, replyToStoryId, localGroupingKey, correlationId, bubbleUpEmojiOrStickersets) = message else {
            return message
        }
        // A rich message keeps its text in a page of its own; leave those alone.
        if originalAttributes.contains(where: { $0 is RichTextMessageAttribute }) {
            return message
        }
        var text = originalText
        var attributes = originalAttributes
        var mediaReference = originalMediaReference

        if stripTracking {
            let currentEntities = (attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities ?? []
            if let (updatedText, updatedEntities) = phantomTextWithoutLinkTracking(text: text, entities: currentEntities) {
                text = updatedText
                if let index = attributes.firstIndex(where: { $0 is TextEntitiesMessageAttribute }) {
                    attributes[index] = TextEntitiesMessageAttribute(entities: updatedEntities)
                }
            }
        }

        if disablePreviews {
            if let media = mediaReference?.media, media is TelegramMediaWebpage {
                mediaReference = nil
            }
            if mediaReference == nil {
                var flags: OutgoingContentInfoFlags = [.disableLinkPreviews]
                if let index = attributes.firstIndex(where: { $0 is OutgoingContentInfoMessageAttribute }) {
                    if let current = attributes[index] as? OutgoingContentInfoMessageAttribute {
                        flags.formUnion(current.flags)
                    }
                    attributes[index] = OutgoingContentInfoMessageAttribute(flags: flags)
                } else {
                    attributes.append(OutgoingContentInfoMessageAttribute(flags: flags))
                }
            }
        }

        return .message(text: text, attributes: attributes, inlineStickers: inlineStickers, mediaReference: mediaReference, threadId: threadId, replyToMessageId: replyToMessageId, replyToStoryId: replyToStoryId, localGroupingKey: localGroupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: bubbleUpEmojiOrStickersets)
    }
}

/// How far ahead a message sent in ghost mode is scheduled. Long enough to reach the server
/// before the time comes, short enough to read as sent right away.
private let phantomGhostScheduleDelay: Int32 = 12

/// Ghost sending: without a notification sound, and while the online status is hidden, as a
/// message scheduled a few seconds ahead, which the server posts without showing the sender online.
///
/// A batch is changed as a whole, so an album is never split between scheduled and not.
func phantomGhostOutgoingMessages(_ messages: [EnqueueMessage], peerId: PeerId, accountPeerId: PeerId, remoteTimestamp: Int32) -> [EnqueueMessage] {
    // Saved Messages show no one as online and notify no one.
    if peerId == accountPeerId {
        return messages
    }
    let isHidingOnline = PhantomSettings.isHidingOnline && !PhantomSettings.isGhostException(peerId.toInt64())
    let silent: Bool
    switch PhantomSettings.silentSendMode {
    case .never:
        silent = false
    case .inGhostMode:
        silent = isHidingOnline
    case .always:
        silent = true
    }
    var schedule = PhantomSettings.scheduledSendInGhost && isHidingOnline
    // Secret chats cannot schedule.
    if peerId.namespace == Namespaces.Peer.SecretChat {
        schedule = false
    }
    if !silent && !schedule {
        return messages
    }
    if schedule {
        for message in messages {
            let attributes: [MessageAttribute]
            switch message {
            case let .message(_, messageAttributes, _, _, _, _, _, _, _, _):
                attributes = messageAttributes
            case let .forward(_, _, _, messageAttributes, _):
                attributes = messageAttributes
            }
            // Already scheduled, a quick reply, or a paid message: leave the whole batch as it is.
            if attributes.contains(where: { $0 is OutgoingScheduleInfoMessageAttribute || $0 is OutgoingQuickReplyMessageAttribute || $0 is PaidStarsMessageAttribute }) {
                schedule = false
                break
            }
        }
    }
    if !silent && !schedule {
        return messages
    }
    let scheduleTime = remoteTimestamp + phantomGhostScheduleDelay
    return messages.map { message -> EnqueueMessage in
        return message.withUpdatedAttributes { attributes in
            var attributes = attributes
            if silent {
                if let index = attributes.firstIndex(where: { $0 is NotificationInfoMessageAttribute }), let current = attributes[index] as? NotificationInfoMessageAttribute {
                    attributes[index] = NotificationInfoMessageAttribute(flags: current.flags.union(.muted))
                } else {
                    attributes.append(NotificationInfoMessageAttribute(flags: .muted))
                }
            }
            if schedule {
                attributes.append(OutgoingScheduleInfoMessageAttribute(scheduleTime: scheduleTime, repeatPeriod: nil))
            }
            return attributes
        }
    }
}
