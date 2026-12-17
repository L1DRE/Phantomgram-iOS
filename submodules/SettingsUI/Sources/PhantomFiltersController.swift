import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import PromptUI
import LocalizedPeerData

private final class PhantomFiltersArguments {
    let context: AccountContext
    let toggleEnabled: (Bool) -> Void
    let openFilter: (PhantomMessageFilter) -> Void
    let addFilter: () -> Void
    let openBanned: (EnginePeer) -> Void
    let showHidden: () -> Void

    init(context: AccountContext, toggleEnabled: @escaping (Bool) -> Void, openFilter: @escaping (PhantomMessageFilter) -> Void, addFilter: @escaping () -> Void, openBanned: @escaping (EnginePeer) -> Void, showHidden: @escaping () -> Void) {
        self.context = context
        self.toggleEnabled = toggleEnabled
        self.openFilter = openFilter
        self.addFilter = addFilter
        self.openBanned = openBanned
        self.showHidden = showHidden
    }
}

private enum PhantomFiltersSection: Int32 {
    case master
    case filters
    case banned
    case hidden
}

private enum PhantomFiltersEntry: ItemListNodeEntry {
    case enabled(Int32, String, Bool)
    case header(PhantomFiltersSection, Int32, String)
    case filter(Int32, PhantomMessageFilter, String)
    case add(Int32, String)
    case footer(PhantomFiltersSection, Int32, String)
    case banned(Int32, EnginePeer, String)
    case showHidden(Int32, String)

    var section: ItemListSectionId {
        switch self {
        case .enabled:
            return PhantomFiltersSection.master.rawValue
        case .filter, .add:
            return PhantomFiltersSection.filters.rawValue
        case .banned:
            return PhantomFiltersSection.banned.rawValue
        case .showHidden:
            return PhantomFiltersSection.hidden.rawValue
        case let .header(section, _, _), let .footer(section, _, _):
            return section.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case let .enabled(id, _, _), let .header(_, id, _), let .filter(id, _, _), let .add(id, _), let .footer(_, id, _), let .banned(id, _, _), let .showHidden(id, _):
            return id
        }
    }

    static func ==(lhs: PhantomFiltersEntry, rhs: PhantomFiltersEntry) -> Bool {
        switch lhs {
        case let .enabled(id, title, value):
            if case .enabled(id, title, value) = rhs {
                return true
            }
            return false
        case let .header(section, id, text):
            if case .header(section, id, text) = rhs {
                return true
            }
            return false
        case let .filter(id, filter, label):
            if case .filter(id, filter, label) = rhs {
                return true
            }
            return false
        case let .add(id, title):
            if case .add(id, title) = rhs {
                return true
            }
            return false
        case let .footer(section, id, text):
            if case .footer(section, id, text) = rhs {
                return true
            }
            return false
        case let .banned(id, peer, title):
            if case .banned(id, peer, title) = rhs {
                return true
            }
            return false
        case let .showHidden(id, title):
            if case .showHidden(id, title) = rhs {
                return true
            }
            return false
        }
    }

    static func <(lhs: PhantomFiltersEntry, rhs: PhantomFiltersEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! PhantomFiltersArguments
        switch self {
        case let .enabled(_, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggleEnabled(value)
            })
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .filter(_, filter, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: filter.pattern, label: label, labelStyle: filter.isEnabled && filter.isValid ? .text : .coloredText(presentationData.theme.list.itemDestructiveColor), sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: {
                arguments.openFilter(filter)
            })
        case let .add(_, title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.addFilter()
            })
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .banned(_, peer, title):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, context: arguments.context, iconPeer: peer, title: title, label: "", sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: {
                arguments.openBanned(peer)
            })
        case let .showHidden(_, title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.showHidden()
            })
        }
    }
}

private struct PhantomFiltersStrings {
    let isRussian: Bool

    private func t(_ ru: String, _ en: String) -> String {
        return self.isRussian ? ru : en
    }

    var title: String { return t("Фильтры", "Filters") }
    var enabledTitle: String { return t("Фильтры включены", "Filters On") }
    var filtersHeader: String { return t("РЕГУЛЯРНЫЕ ВЫРАЖЕНИЯ", "REGULAR EXPRESSIONS") }
    var chatFiltersHeader: String { return t("ФИЛЬТРЫ ЭТОГО ЧАТА", "FILTERS OF THIS CHAT") }
    var addTitle: String { return t("Добавить фильтр", "Add a Filter") }
    var filtersFooter: String { return t("Входящие сообщения, текст которых совпадает с выражением, не показываются в чатах. Ничего не удаляется: выключите фильтр, и сообщения вернутся при следующем открытии чата.", "Incoming messages whose text matches an expression are not shown in chats. Nothing is deleted: turn a filter off and the messages come back when the chat is opened again.") }
    var chatFiltersFooter: String { return t("Эти фильтры действуют только в этом чате и работают, пока включён общий переключатель фильтров в настройках Phantomgram.", "These filters apply only in this chat, while the Filters switch in the Phantomgram settings is on.") }
    var bannedHeader: String { return t("ТЕНЕВОЙ БАН", "SHADOW BAN") }
    var bannedFooter: String { return t("Сообщения этих людей скрыты во всех чатах на этом устройстве. Добавить человека — в его профиле.", "Messages from these people are hidden in every chat on this device. Add someone from their profile.") }
    var on: String { return t("вкл", "on") }
    var off: String { return t("выкл", "off") }
    var invalid: String { return t("ошибка", "invalid") }
    var caseSensitive: String { return t("Aa", "Aa") }
    var prompt: String { return t("Регулярное выражение", "Regular expression") }
    var placeholder: String { return t("например: (?i)казино|ставки", "for example: (?i)casino|betting") }
    var invalidAlert: String { return t("Это выражение не компилируется. Проверьте скобки и экранирование.", "This expression does not compile. Check the brackets and escaping.") }
    var edit: String { return t("Изменить", "Edit") }
    var turnOn: String { return t("Включить", "Turn On") }
    var turnOff: String { return t("Выключить", "Turn Off") }
    var makeCaseSensitive: String { return t("Учитывать регистр", "Match Case") }
    var makeCaseInsensitive: String { return t("Не учитывать регистр", "Ignore Case") }
    var delete: String { return t("Удалить", "Delete") }
    func showHidden(_ count: Int) -> String { return t("Показать скрытые сообщения (\(count))", "Show Hidden Messages (\(count))") }
    var unban: String { return t("Убрать из теневого бана", "Remove from Shadow Ban") }

    func label(_ filter: PhantomMessageFilter) -> String {
        if !filter.isValid {
            return self.invalid
        }
        var result = filter.isEnabled ? self.on : self.off
        if !filter.caseInsensitive {
            result += " · " + self.caseSensitive
        }
        return result
    }
}

private struct PhantomFiltersState: Equatable {
    var filtersEnabled: Bool
    var filters: [PhantomMessageFilter]
    var bannedIds: [Int64]
    var hiddenCount: Int

    static func current(peerId: EnginePeer.Id?) -> PhantomFiltersState {
        return PhantomFiltersState(filtersEnabled: PhantomFilters.filtersEnabled, filters: PhantomFilters.filtersForPeer(peerId?.toInt64()), bannedIds: peerId == nil ? PhantomFilters.shadowBanned.sorted() : [], hiddenCount: peerId.flatMap(PhantomFilters.hiddenMessageCount(peerId:)) ?? 0)
    }
}

private func phantomFiltersEntries(strings: PhantomFiltersStrings, peerId: Int64?, state: PhantomFiltersState, bannedPeers: [Int64: EnginePeer], presentationData: PresentationData) -> [PhantomFiltersEntry] {
    var entries: [PhantomFiltersEntry] = []
    var nextId: Int32 = 0

    if peerId == nil {
        entries.append(.enabled(nextId, strings.enabledTitle, state.filtersEnabled))
        nextId += 1
    }

    entries.append(.header(.filters, nextId, peerId == nil ? strings.filtersHeader : strings.chatFiltersHeader))
    nextId += 1
    for filter in state.filters {
        entries.append(.filter(nextId, filter, strings.label(filter)))
        nextId += 1
    }
    entries.append(.add(nextId, strings.addTitle))
    nextId += 1
    entries.append(.footer(.filters, nextId, peerId == nil ? strings.filtersFooter : strings.chatFiltersFooter))
    nextId += 1

    if peerId == nil {
        entries.append(.header(.banned, nextId, strings.bannedHeader))
        nextId += 1
        for id in state.bannedIds {
            // Peers of other accounts on this device do not resolve here.
            guard let peer = bannedPeers[id] else {
                continue
            }
            entries.append(.banned(nextId, peer, peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)))
            nextId += 1
        }
        entries.append(.footer(.banned, nextId, strings.bannedFooter))
        nextId += 1
    } else if state.hiddenCount != 0 {
        entries.append(.showHidden(nextId, strings.showHidden(state.hiddenCount)))
        nextId += 1
    }
    return entries
}

/// The message filters for every chat (with the shadow ban list) when `peerId` is nil, or the
/// filters of one chat.
public func phantomFiltersController(context: AccountContext, peerId: EnginePeer.Id?) -> ViewController {
    let rawPeerId = peerId?.toInt64()
    let statePromise = ValuePromise(PhantomFiltersState.current(peerId: peerId), ignoreRepeated: true)
    let reload: () -> Void = {
        statePromise.set(PhantomFiltersState.current(peerId: peerId))
    }

    var presentImpl: ((ViewController) -> Void)?

    func currentStrings() -> PhantomFiltersStrings {
        return PhantomFiltersStrings(isRussian: context.sharedContext.currentPresentationData.with { $0 }.strings.primaryComponent.languageCode.hasPrefix("ru"))
    }

    func presentAlert(_ text: String) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        presentImpl?(textAlertController(context: context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]))
    }

    /// Asks for a pattern; `completion` gets one that compiles.
    func askForPattern(initial: String?, completion: @escaping (String) -> Void) {
        let strings = currentStrings()
        presentImpl?(promptController(context: context, text: strings.prompt, value: initial, placeholder: strings.placeholder, characterLimit: 1000, apply: { value in
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
                return
            }
            if (try? NSRegularExpression(pattern: value, options: [])) == nil {
                Queue.mainQueue().after(0.3) {
                    presentAlert(strings.invalidAlert)
                }
                return
            }
            completion(value)
        }))
    }

    let arguments = PhantomFiltersArguments(context: context, toggleEnabled: { value in
        PhantomFilters.filtersEnabled = value
        reload()
    }, openFilter: { filter in
        let strings = currentStrings()
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let actionSheet = ActionSheetController(presentationData: presentationData)
        var items: [ActionSheetItem] = []
        items.append(ActionSheetButtonItem(title: strings.edit, color: .accent, action: { [weak actionSheet] in
            actionSheet?.dismissAnimated()
            askForPattern(initial: filter.pattern, completion: { pattern in
                var updated = filter
                updated.pattern = pattern
                PhantomFilters.updateFilter(updated)
                reload()
            })
        }))
        items.append(ActionSheetButtonItem(title: filter.isEnabled ? strings.turnOff : strings.turnOn, color: .accent, action: { [weak actionSheet] in
            actionSheet?.dismissAnimated()
            var updated = filter
            updated.isEnabled = !filter.isEnabled
            PhantomFilters.updateFilter(updated)
            reload()
        }))
        items.append(ActionSheetButtonItem(title: filter.caseInsensitive ? strings.makeCaseSensitive : strings.makeCaseInsensitive, color: .accent, action: { [weak actionSheet] in
            actionSheet?.dismissAnimated()
            var updated = filter
            updated.caseInsensitive = !filter.caseInsensitive
            PhantomFilters.updateFilter(updated)
            reload()
        }))
        items.append(ActionSheetButtonItem(title: strings.delete, color: .destructive, action: { [weak actionSheet] in
            actionSheet?.dismissAnimated()
            PhantomFilters.removeFilter(id: filter.id)
            reload()
        }))
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })])
        ])
        presentImpl?(actionSheet)
    }, addFilter: {
        askForPattern(initial: nil, completion: { pattern in
            PhantomFilters.addFilter(PhantomMessageFilter(pattern: pattern, peerId: rawPeerId))
            reload()
        })
    }, openBanned: { peer in
        let strings = currentStrings()
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let actionSheet = ActionSheetController(presentationData: presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: strings.unban, color: .destructive, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
                PhantomFilters.setShadowBanned(peer.id.toInt64(), false)
                reload()
            })]),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })])
        ])
        presentImpl?(actionSheet)
    }, showHidden: {
        if let peerId = peerId {
            PhantomFilters.showHiddenMessages(peerId: peerId)
            reload()
        }
    })

    let dataSignal: Signal<(PhantomFiltersState, [Int64: EnginePeer]), NoError> = statePromise.get()
    |> mapToSignal { state -> Signal<(PhantomFiltersState, [Int64: EnginePeer]), NoError> in
        if state.bannedIds.isEmpty {
            return .single((state, [:]))
        }
        return context.engine.data.get(EngineDataMap(state.bannedIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: EnginePeer.Id($0)) }))
        |> map { peers -> (PhantomFiltersState, [Int64: EnginePeer]) in
            var result: [Int64: EnginePeer] = [:]
            for (id, peer) in peers {
                if let peer = peer {
                    result[id.toInt64()] = peer
                }
            }
            return (state, result)
        }
    }

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        dataSignal
    )
    |> map { presentationData, data -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var presentationData = presentationData
        presentationData = presentationData.withUpdated(theme: presentationData.theme.withModalBlocksBackground())
        let strings = PhantomFiltersStrings(isRussian: presentationData.strings.primaryComponent.languageCode.hasPrefix("ru"))

        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(strings.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: phantomFiltersEntries(strings: strings, peerId: rawPeerId, state: data.0, bannedPeers: data.1, presentationData: presentationData), style: .blocks, animateChanges: true)

        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    presentImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    return controller
}
