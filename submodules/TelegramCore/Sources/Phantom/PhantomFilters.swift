import Foundation
import Postbox

/// One message filter: incoming messages whose text matches the pattern are hidden.
public struct PhantomMessageFilter: Equatable {
    public var id: Int64
    /// An `NSRegularExpression` pattern.
    public var pattern: String
    /// The chat the filter applies to, as a raw peer id; nil for every chat.
    public var peerId: Int64?
    public var caseInsensitive: Bool
    public var isEnabled: Bool

    public init(id: Int64 = Int64.random(in: 1 ... Int64.max), pattern: String, peerId: Int64?, caseInsensitive: Bool = true, isEnabled: Bool = true) {
        self.id = id
        self.pattern = pattern
        self.peerId = peerId
        self.caseInsensitive = caseInsensitive
        self.isEnabled = isEnabled
    }

    fileprivate var dictionary: [String: Any] {
        var result: [String: Any] = [
            "i": NSNumber(value: self.id),
            "p": self.pattern,
            "c": self.caseInsensitive,
            "e": self.isEnabled
        ]
        if let peerId = self.peerId {
            result["chat"] = NSNumber(value: peerId)
        }
        return result
    }

    fileprivate init?(dictionary: [String: Any]) {
        guard let id = dictionary["i"] as? NSNumber, let pattern = dictionary["p"] as? String else {
            return nil
        }
        self.id = id.int64Value
        self.pattern = pattern
        self.peerId = (dictionary["chat"] as? NSNumber)?.int64Value
        self.caseInsensitive = dictionary["c"] as? Bool ?? true
        self.isEnabled = dictionary["e"] as? Bool ?? true
    }

    /// Whether the pattern compiles; a filter that does not is kept but never matches.
    public var isValid: Bool {
        return (try? NSRegularExpression(pattern: self.pattern, options: [])) != nil
    }
}

/// Local hiding of incoming messages: regular-expression filters (for every chat or one chat) and
/// a "shadow ban" list of senders whose messages are never shown. Nothing is sent to the server
/// and nothing is deleted: turning a filter off brings the messages back.
public enum PhantomFilters {
    private enum Key {
        static let filtersEnabled = "phantom.filtersEnabled"
        static let filters = "phantom.filters"
        static let shadowBanned = "phantom.shadowBanned"
        static let hiddenMessages = "phantom.hiddenMessages"
    }

    /// At most this many messages are hidden one by one; the oldest are shown again.
    private static let maximumHiddenMessages = 5000

    private struct Compiled {
        var filtersEnabled: Bool
        var global: [NSRegularExpression]
        var byPeer: [Int64: [NSRegularExpression]]
        var shadowBanned: Set<Int64>
        var hiddenMessages: Set<String>
    }

    private static let lock = NSLock()
    /// Rebuilt lazily after every change, so the chat history (which asks for every message on
    /// every update, off the main thread) never parses the settings.
    private static var compiled: Compiled?

    private static func changed() {
        lock.lock()
        compiled = nil
        lock.unlock()
        NotificationCenter.default.post(name: PhantomSettings.didChangeNotification, object: nil)
    }

    /// The master switch for the filters; the shadow ban list works without it.
    public static var filtersEnabled: Bool {
        get { return UserDefaults.standard.bool(forKey: Key.filtersEnabled) }
        set {
            UserDefaults.standard.set(newValue, forKey: Key.filtersEnabled)
            changed()
        }
    }

    public static var filters: [PhantomMessageFilter] {
        get {
            let stored = UserDefaults.standard.array(forKey: Key.filters) as? [[String: Any]] ?? []
            return stored.compactMap(PhantomMessageFilter.init(dictionary:))
        }
        set {
            UserDefaults.standard.set(newValue.map(\.dictionary), forKey: Key.filters)
            changed()
        }
    }

    public static func filtersForPeer(_ peerId: Int64?) -> [PhantomMessageFilter] {
        return filters.filter { $0.peerId == peerId }
    }

    public static func addFilter(_ filter: PhantomMessageFilter) {
        var current = filters
        current.append(filter)
        filters = current
    }

    public static func updateFilter(_ filter: PhantomMessageFilter) {
        var current = filters
        if let index = current.firstIndex(where: { $0.id == filter.id }) {
            current[index] = filter
            filters = current
        }
    }

    public static func removeFilter(id: Int64) {
        filters = filters.filter { $0.id != id }
    }

    /// Senders whose messages are hidden everywhere, as raw peer ids.
    public static var shadowBanned: Set<Int64> {
        get {
            let values = UserDefaults.standard.array(forKey: Key.shadowBanned) as? [NSNumber] ?? []
            return Set(values.map { $0.int64Value })
        }
        set {
            UserDefaults.standard.set(newValue.sorted().map { NSNumber(value: $0) }, forKey: Key.shadowBanned)
            changed()
        }
    }

    public static func isShadowBanned(_ peerId: Int64) -> Bool {
        return currentCompiled().shadowBanned.contains(peerId)
    }

    public static func setShadowBanned(_ peerId: Int64, _ value: Bool) {
        var current = shadowBanned
        if value {
            current.insert(peerId)
        } else {
            current.remove(peerId)
        }
        shadowBanned = current
    }

    private static func hiddenKey(_ id: MessageId) -> String {
        return "\(id.peerId.toInt64()):\(id.namespace):\(id.id)"
    }

    private static func storedHiddenMessages() -> [String] {
        return UserDefaults.standard.stringArray(forKey: Key.hiddenMessages) ?? []
    }

    /// Hides messages on this device only, without deleting them anywhere.
    public static func hideMessages(_ ids: [EngineMessage.Id]) {
        var stored = storedHiddenMessages()
        let existing = Set(stored)
        for id in ids {
            let key = hiddenKey(id)
            if !existing.contains(key) {
                stored.append(key)
            }
        }
        if stored.count > maximumHiddenMessages {
            stored.removeFirst(stored.count - maximumHiddenMessages)
        }
        UserDefaults.standard.set(stored, forKey: Key.hiddenMessages)
        changed()
    }

    /// The number of messages hidden one by one in a chat.
    public static func hiddenMessageCount(peerId: EnginePeer.Id) -> Int {
        let prefix = "\(peerId.toInt64()):"
        return storedHiddenMessages().reduce(0, { $0 + ($1.hasPrefix(prefix) ? 1 : 0) })
    }

    /// Shows again every message hidden one by one in a chat.
    public static func showHiddenMessages(peerId: EnginePeer.Id) {
        let prefix = "\(peerId.toInt64()):"
        UserDefaults.standard.set(storedHiddenMessages().filter { !$0.hasPrefix(prefix) }, forKey: Key.hiddenMessages)
        changed()
    }

    private static func currentCompiled() -> Compiled {
        lock.lock()
        defer { lock.unlock() }
        if let compiled = compiled {
            return compiled
        }
        var result = Compiled(filtersEnabled: UserDefaults.standard.bool(forKey: Key.filtersEnabled), global: [], byPeer: [:], shadowBanned: shadowBanned, hiddenMessages: Set(storedHiddenMessages()))
        for filter in filters where filter.isEnabled {
            guard let expression = try? NSRegularExpression(pattern: filter.pattern, options: filter.caseInsensitive ? [.caseInsensitive] : []) else {
                continue
            }
            if let peerId = filter.peerId {
                result.byPeer[peerId, default: []].append(expression)
            } else {
                result.global.append(expression)
            }
        }
        compiled = result
        return result
    }

    /// Whether the chat history should leave this message out. Filters and the shadow ban hide
    /// only incoming messages from someone, never service messages or your own; a message hidden
    /// by hand is hidden whatever it is.
    public static func shouldHide(_ message: Message) -> Bool {
        let compiled = currentCompiled()
        if !compiled.hiddenMessages.isEmpty && compiled.hiddenMessages.contains(hiddenKey(message.id)) {
            return true
        }
        guard message.flags.contains(.Incoming) else {
            return false
        }
        if message.media.contains(where: { $0 is TelegramMediaAction }) {
            return false
        }
        if let author = message.author, compiled.shadowBanned.contains(author.id.toInt64()) {
            return true
        }
        if !compiled.filtersEnabled || message.text.isEmpty {
            return false
        }
        let peerExpressions = compiled.byPeer[message.id.peerId.toInt64()] ?? []
        if compiled.global.isEmpty && peerExpressions.isEmpty {
            return false
        }
        let text = message.text
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        for expression in compiled.global {
            if expression.firstMatch(in: text, options: [], range: range) != nil {
                return true
            }
        }
        for expression in peerExpressions {
            if expression.firstMatch(in: text, options: [], range: range) != nil {
                return true
            }
        }
        return false
    }

    public static func shouldHide(_ message: EngineMessage) -> Bool {
        return shouldHide(message._asMessage())
    }

    /// The filters and the ban list for the settings backup.
    static func exportedValues() -> [String: Any] {
        var values: [String: Any] = [:]
        values[Key.filtersEnabled] = filtersEnabled
        values[Key.filters] = filters.map(\.dictionary)
        values[Key.shadowBanned] = shadowBanned.sorted()
        return values
    }

    static func importValues(_ values: [String: Any]) {
        let defaults = UserDefaults.standard
        if let value = values[Key.filtersEnabled] as? Bool {
            defaults.set(value, forKey: Key.filtersEnabled)
        }
        if let value = values[Key.filters] as? [[String: Any]] {
            defaults.set(value.compactMap(PhantomMessageFilter.init(dictionary:)).map(\.dictionary), forKey: Key.filters)
        }
        if let value = values[Key.shadowBanned] as? [NSNumber] {
            defaults.set(value, forKey: Key.shadowBanned)
        }
        lock.lock()
        compiled = nil
        lock.unlock()
    }
}
