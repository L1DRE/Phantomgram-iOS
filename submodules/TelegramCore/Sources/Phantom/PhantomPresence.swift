import Foundation
import Postbox
import SwiftSignalKit
import TelegramApi

/// The server shows the sender as online for a while after a message goes out. With the online
/// status hidden and "offline after sending" on, report the account offline again right away.
///
/// Scheduled messages are posted by the server and show no one online, so they need nothing.
func phantomReportOfflineAfterSending(network: Network, messages: [Message]) {
    guard PhantomSettings.sendOfflineAfterOnline, PhantomSettings.isHidingOnline else {
        return
    }
    if !messages.contains(where: { $0.id.namespace == Namespaces.Message.Local }) {
        return
    }
    let _ = (network.request(Api.functions.account.updateStatus(offline: .boolTrue))
    |> `catch` { _ -> Signal<Api.Bool, NoError> in
        return .single(.boolFalse)
    }).start()
}
