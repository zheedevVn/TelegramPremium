import Foundation
import SwiftUI
import UIKit
import RGSwiftUI
import RGStrings
import RGSimpleSettings
import AccountContext
import Display

private struct RGLocalAutoReplyView: View {
    @Environment(\.lang) private var lang
    let accountId: Int64
    @State private var config: RGLocalAutoReplyConfig

    init(accountId: Int64) {
        self.accountId = accountId
        _config = State(initialValue: RGLocalAutoReplyManager.shared.config(accountId: accountId))
    }

    var body: some View {
        RGSettingsList {
            RGSettingsSection(footer: Text("LocalAutoReply.Notice".i18n(lang))) {
                Toggle("LocalAutoReply.Enabled".i18n(lang), isOn: $config.enabled)
                    .rgSettingsLink("enabled")
                Toggle("LocalAutoReply.PrivateOnly".i18n(lang), isOn: $config.privateChatsOnly)
                    .rgSettingsLink("privateOnly")
                Stepper(
                    value: Binding(
                        get: { Int(config.cooldownMinutes) },
                        set: { config.cooldownMinutes = Int32($0) }
                    ),
                    in: 1...1440,
                    step: 5
                ) {
                    Text(String(format: "LocalAutoReply.Cooldown".i18n(lang), Int(config.cooldownMinutes)))
                }.rgSettingsLink("cooldown")
            }
            RGSettingsSection(header: Text("LocalAutoReply.GreetingHeader".i18n(lang))) {
                TextField("LocalAutoReply.GreetingPlaceholder".i18n(lang), text: $config.greetingMessage)
                    .rgSettingsLink("greeting")
            }
            RGSettingsSection(header: Text("LocalAutoReply.AwayHeader".i18n(lang))) {
                TextField("LocalAutoReply.AwayPlaceholder".i18n(lang), text: $config.awayMessage)
                    .rgSettingsLink("away")
            }
        }
        .onChange(of: config) { newValue in
            RGLocalAutoReplyManager.shared.setConfig(newValue, accountId: accountId)
            RGSimpleSettings.shared.localAutoReplyEnabled = newValue.enabled
        }
    }
}

func rgLocalAutoReplyController(context: AccountContext, focusSetting: String? = nil) -> ViewController {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let controller = LegacySwiftUIController(presentation: .navigation, theme: data.theme, strings: data.strings)
    controller.bindAppearance(context.sharedContext.presentationData)
    controller.title = "LocalAutoReply.Title".i18n(data.strings.rgLanguageCode)
    let content = RGSwiftUIView(legacyController: controller, manageSafeArea: true, content: {
        RGLocalAutoReplyView(accountId: context.account.peerId.toInt64())
    })
    controller.bind(controller: UIHostingController(rootView: content.rgSettingsPage("localAutoReply", focus: focusSetting), ignoreSafeArea: true))
    return controller
}
