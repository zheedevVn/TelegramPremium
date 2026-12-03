// MARK: Regram — Export and import account session tokens to add additional accounts.
import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AccountContext
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import RGSettingsUI
import RGSwiftUI
import RGStrings
import UndoUI

public struct RGAccountTokenFile: Codable {
    public let version: Int
    public let exportedAt: Date
    public let backupData: AccountBackupData

    public init(version: Int = 1, exportedAt: Date = Date(), backupData: AccountBackupData) {
        self.version = version
        self.exportedAt = exportedAt
        self.backupData = backupData
    }
}

private enum RGAccountTokenError: Error {
    case unavailable
    case invalidFile
    case duplicateCurrentAccount
}

private func decodeAccountToken(from data: Data) throws -> AccountBackupData {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let backupData: AccountBackupData
    if let wrapped = try? decoder.decode(RGAccountTokenFile.self, from: data) {
        backupData = wrapped.backupData
    } else if let raw = try? JSONDecoder().decode(AccountBackupData.self, from: data) {
        backupData = raw
    } else {
        throw RGAccountTokenError.invalidFile
    }
    guard backupData.masterDatacenterId > 0,
          backupData.peerId != 0,
          !backupData.masterDatacenterKey.isEmpty else {
        throw RGAccountTokenError.invalidFile
    }
    return backupData
}

private struct RGAccountTokenView: View {
    @Environment(\.lang) private var lang
    let currentPeerId: Int64
    let exportFile: (@escaping (Result<Void, Error>) -> Void) -> Void
    let copyToken: (@escaping (Result<Void, Error>) -> Void) -> Void
    let importFile: (@escaping (Result<AccountBackupData, Error>) -> Void) -> Void
    let addAccount: (AccountBackupData) -> Void
    let presentError: (Error) -> Void

    @State private var busy = false
    @State private var candidate: AccountBackupData?

    var body: some View {
        RGSettingsList {
            RGSettingsSection(
                header: Text("AccountToken.ExportHeader".i18n(lang)),
                footer: Text("AccountToken.ExportNotice".i18n(lang))
            ) {
                HStack {
                    Text("AccountToken.CurrentAccountId".i18n(lang))
                    Spacer()
                    Text("\(currentPeerId)").rgSecondaryText()
                }
                Button("AccountToken.ExportButton".i18n(lang)) {
                    busy = true
                    exportFile { result in
                        busy = false
                        if case let .failure(error) = result {
                            presentError(error)
                        }
                    }
                }.disabled(busy)
                Button("AccountToken.CopyButton".i18n(lang)) {
                    busy = true
                    copyToken { result in
                        busy = false
                        if case let .failure(error) = result {
                            presentError(error)
                        }
                    }
                }.disabled(busy)
            }

            RGSettingsSection(
                header: Text("AccountToken.ImportHeader".i18n(lang)),
                footer: Text("AccountToken.ImportNotice".i18n(lang))
            ) {
                Button("AccountToken.ImportButton".i18n(lang)) {
                    busy = true
                    importFile { result in
                        busy = false
                        switch result {
                        case let .success(data):
                            candidate = data
                        case let .failure(error):
                            if !(error is CancellationError) {
                                presentError(error)
                            }
                        }
                    }
                }.disabled(busy)
                if busy {
                    ProgressView()
                }
            }

            if let candidate {
                RGSettingsSection(header: Text("AccountToken.PreviewHeader".i18n(lang))) {
                    HStack {
                        Text("AccountToken.AccountId".i18n(lang))
                        Spacer()
                        Text("\(candidate.peerId)").rgSecondaryText()
                    }
                    HStack {
                        Text("AccountToken.Datacenter".i18n(lang))
                        Spacer()
                        Text("DC \(candidate.masterDatacenterId)").rgSecondaryText()
                    }
                    Button("AccountToken.LoginButton".i18n(lang)) {
                        addAccount(candidate)
                        self.candidate = nil
                    }
                    Button("AccountToken.CancelButton".i18n(lang), role: .destructive) {
                        self.candidate = nil
                    }
                }
            }
        }
    }
}

func rgAccountTokenController(context: AccountContext) -> ViewController {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let controller = LegacySwiftUIController(presentation: .navigation, theme: data.theme, strings: data.strings)
    controller.bindAppearance(context.sharedContext.presentationData)
    controller.title = "AccountToken.Title".i18n(data.strings.rgLanguageCode)

    let currentPeerId = context.account.peerId.toInt64()

    let content = RGSwiftUIView(legacyController: controller, manageSafeArea: true, content: {
        RGAccountTokenView(
            currentPeerId: currentPeerId,
            exportFile: { [weak controller] completion in
                let _ = (accountBackupData(postbox: context.account.postbox) |> take(1) |> deliverOnMainQueue).start(next: { backupData in
                    guard let backupData else {
                        completion(.failure(RGAccountTokenError.unavailable))
                        return
                    }
                    guard let controller, var presenter = controller.view.window?.rootViewController else {
                        completion(.failure(RGAccountTokenError.unavailable))
                        return
                    }
                    while let next = presenter.presentedViewController { presenter = next }
                    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    do {
                        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                        let file = directory.appendingPathComponent("TelegramPremium-Token-\(backupData.peerId).json")
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        encoder.dateEncodingStrategy = .iso8601
                        let payload = try encoder.encode(RGAccountTokenFile(backupData: backupData))
                        try payload.write(to: file, options: .atomic)
                        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
                        share.popoverPresentationController?.sourceView = presenter.view
                        share.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
                        share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: directory) }
                        presenter.present(share, animated: true)
                        completion(.success(()))
                    } catch {
                        completion(.failure(error))
                    }
                })
            },
            copyToken: { [weak controller] completion in
                let _ = (accountBackupData(postbox: context.account.postbox) |> take(1) |> deliverOnMainQueue).start(next: { backupData in
                    guard let backupData else {
                        completion(.failure(RGAccountTokenError.unavailable))
                        return
                    }
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        encoder.dateEncodingStrategy = .iso8601
                        let payload = try encoder.encode(RGAccountTokenFile(backupData: backupData))
                        UIPasteboard.general.string = String(data: payload, encoding: .utf8)
                        let current = context.sharedContext.currentPresentationData.with { $0 }
                        controller?.present(okUndoController("AccountToken.Copied".i18n(current.strings.rgLanguageCode), current), in: .window(.root))
                        completion(.success(()))
                    } catch {
                        completion(.failure(error))
                    }
                })
            },
            importFile: { [weak controller] completion in
                let current = context.sharedContext.currentPresentationData.with { $0 }
                let picker = RGFontDocumentPickerController(theme: current.theme, contentTypes: [.json, .data]) { url in
                    guard let url else {
                        completion(.failure(CancellationError()))
                        return
                    }
                    DispatchQueue.global(qos: .userInitiated).async {
                        let result = Result<AccountBackupData, Error> {
                            let rawData = try Data(contentsOf: url)
                            return try decodeAccountToken(from: rawData)
                        }
                        try? FileManager.default.removeItem(at: url)
                        DispatchQueue.main.async {
                            completion(result)
                        }
                    }
                }
                controller?.present(picker, in: .window(.root))
            },
            addAccount: { [weak controller] backupData in
                let current = context.sharedContext.currentPresentationData.with { $0 }
                let lang = current.strings.rgLanguageCode
                if backupData.peerId == currentPeerId {
                    if let controller {
                        rgPresentSettingsMessage(context: context, controller: controller, titleKey: "AccountToken.ErrorTitle", text: "AccountToken.DuplicateError".i18n(lang))
                    }
                    return
                }
                let _ = (context.sharedContext.accountManager.transaction { transaction -> Void in
                    var maxOrder: Int32 = 0
                    for record in transaction.getRecords() {
                        for attribute in record.attributes {
                            if case let .sortOrder(sortOrder) = attribute {
                                maxOrder = max(maxOrder, sortOrder.order)
                            }
                        }
                    }
                    let newId = transaction.createRecord([
                        .environment(AccountEnvironmentAttribute(environment: .production)),
                        .sortOrder(AccountSortOrderAttribute(order: maxOrder + 1)),
                        .backupData(AccountBackupDataAttribute(data: backupData))
                    ])
                    transaction.setCurrentId(newId)
                } |> deliverOnMainQueue).start(completed: { [weak controller] in
                    controller?.present(okUndoController("AccountToken.ImportSuccess".i18n(lang), current), in: .window(.root))
                })
            },
            presentError: { [weak controller] error in
                guard let controller else { return }
                let current = context.sharedContext.currentPresentationData.with { $0 }
                let lang = current.strings.rgLanguageCode
                let messageKey: String
                if let tokenError = error as? RGAccountTokenError {
                    switch tokenError {
                    case .unavailable: messageKey = "AccountToken.UnavailableError"
                    case .invalidFile: messageKey = "AccountToken.InvalidFileError"
                    case .duplicateCurrentAccount: messageKey = "AccountToken.DuplicateError"
                    }
                } else {
                    messageKey = "AccountToken.InvalidFileError"
                }
                rgPresentSettingsMessage(context: context, controller: controller, titleKey: "AccountToken.ErrorTitle", text: messageKey.i18n(lang))
            }
        )
    })

    controller.bind(controller: UIHostingController(rootView: content.rgSettingsPage("accountToken"), ignoreSafeArea: true))
    return controller
}
