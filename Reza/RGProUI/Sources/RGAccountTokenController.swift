// MARK: Regram — Export and import account session tokens (single & batch) plus account alias notes.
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
import RGSimpleSettings
import RGSwiftUI
import RGStrings
import UndoUI

public struct RGAccountTokenFile: Codable {
    public let version: Int
    public let exportedAt: Date
    public let alias: String?
    public let backupData: AccountBackupData

    public init(version: Int = 1, exportedAt: Date = Date(), alias: String? = nil, backupData: AccountBackupData) {
        self.version = version
        self.exportedAt = exportedAt
        self.alias = alias
        self.backupData = backupData
    }
}

public struct RGAccountTokenBatchEntry: Codable {
    public let alias: String?
    public let backupData: AccountBackupData

    public init(alias: String? = nil, backupData: AccountBackupData) {
        self.alias = alias
        self.backupData = backupData
    }
}

public struct RGAccountTokenBatchFile: Codable {
    public let version: Int
    public let exportedAt: Date
    public let accounts: [RGAccountTokenBatchEntry]

    public init(version: Int = 1, exportedAt: Date = Date(), accounts: [RGAccountTokenBatchEntry]) {
        self.version = version
        self.exportedAt = exportedAt
        self.accounts = accounts
    }
}

private enum RGAccountTokenError: Error {
    case unavailable
    case invalidFile
    case duplicateCurrentAccount
}

private func isValidBackupData(_ data: AccountBackupData) -> Bool {
    return data.masterDatacenterId > 0 && data.peerId != 0 && !data.masterDatacenterKey.isEmpty
}

private func decodeAccountTokens(from data: Data) throws -> [RGAccountTokenBatchEntry] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    if let batch = try? decoder.decode(RGAccountTokenBatchFile.self, from: data) {
        let valid = batch.accounts.filter { isValidBackupData($0.backupData) }
        guard !valid.isEmpty else { throw RGAccountTokenError.invalidFile }
        return valid
    }
    if let wrapped = try? decoder.decode(RGAccountTokenFile.self, from: data), isValidBackupData(wrapped.backupData) {
        return [RGAccountTokenBatchEntry(alias: wrapped.alias, backupData: wrapped.backupData)]
    }
    if let raw = try? JSONDecoder().decode(AccountBackupData.self, from: data), isValidBackupData(raw) {
        return [RGAccountTokenBatchEntry(alias: nil, backupData: raw)]
    }
    throw RGAccountTokenError.invalidFile
}

private struct RGAccountTokenView: View {
    @Environment(\.lang) private var lang
    let currentPeerId: Int64
    let initialAlias: String
    let saveAlias: (String) -> Void
    let exportFile: (@escaping (Result<Void, Error>) -> Void) -> Void
    let exportAllFile: (@escaping (Result<Void, Error>) -> Void) -> Void
    let copyToken: (@escaping (Result<Void, Error>) -> Void) -> Void
    let importFile: (@escaping (Result<[RGAccountTokenBatchEntry], Error>) -> Void) -> Void
    let addAccounts: ([RGAccountTokenBatchEntry]) -> Void
    let presentError: (Error) -> Void

    @State private var busy = false
    @State private var aliasText: String
    @State private var candidates: [RGAccountTokenBatchEntry] = []

    init(
        currentPeerId: Int64,
        initialAlias: String,
        saveAlias: @escaping (String) -> Void,
        exportFile: @escaping (@escaping (Result<Void, Error>) -> Void) -> Void,
        exportAllFile: @escaping (@escaping (Result<Void, Error>) -> Void) -> Void,
        copyToken: @escaping (@escaping (Result<Void, Error>) -> Void) -> Void,
        importFile: @escaping (@escaping (Result<[RGAccountTokenBatchEntry], Error>) -> Void) -> Void,
        addAccounts: @escaping ([RGAccountTokenBatchEntry]) -> Void,
        presentError: @escaping (Error) -> Void
    ) {
        self.currentPeerId = currentPeerId
        self.initialAlias = initialAlias
        self.saveAlias = saveAlias
        self.exportFile = exportFile
        self.exportAllFile = exportAllFile
        self.copyToken = copyToken
        self.importFile = importFile
        self.addAccounts = addAccounts
        self.presentError = presentError
        _aliasText = State(initialValue: initialAlias)
    }

    var body: some View {
        RGSettingsList {
            RGSettingsSection(
                header: Text("AccountToken.AliasHeader".i18n(lang)),
                footer: Text("AccountToken.AliasNotice".i18n(lang))
            ) {
                TextField("AccountToken.AliasPlaceholder".i18n(lang), text: $aliasText)
                Button("AccountToken.AliasSave".i18n(lang)) {
                    saveAlias(aliasText)
                }
            }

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
                Button("AccountToken.ExportAllButton".i18n(lang)) {
                    busy = true
                    exportAllFile { result in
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
                        case let .success(entries):
                            candidates = entries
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

            if !candidates.isEmpty {
                RGSettingsSection(header: Text("AccountToken.PreviewHeader".i18n(lang))) {
                    if candidates.count == 1, let first = candidates.first {
                        HStack {
                            Text("AccountToken.AccountId".i18n(lang))
                            Spacer()
                            Text("\(first.backupData.peerId)").rgSecondaryText()
                        }
                        HStack {
                            Text("AccountToken.Datacenter".i18n(lang))
                            Spacer()
                            Text("DC \(first.backupData.masterDatacenterId)").rgSecondaryText()
                        }
                        if let alias = first.alias, !alias.isEmpty {
                            HStack {
                                Text("AccountToken.AliasHeader".i18n(lang))
                                Spacer()
                                Text(alias).rgSecondaryText()
                            }
                        }
                    } else {
                        HStack {
                            Text("AccountToken.BatchCount".i18n(lang))
                            Spacer()
                            Text("\(candidates.count)").rgSecondaryText()
                        }
                    }
                    Button("AccountToken.LoginButton".i18n(lang)) {
                        addAccounts(candidates)
                        self.candidates = []
                    }
                    Button("AccountToken.CancelButton".i18n(lang), role: .destructive) {
                        self.candidates = []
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
    let currentAccountId = context.account.id.int64
    let currentAlias = RGSimpleSettings.shared.accountAlias(for: currentAccountId) ?? ""

    let presentShareFile: (Data, String, @escaping (Result<Void, Error>) -> Void) -> Void = { [weak controller] payload, filename, completion in
        guard let controller, var presenter = controller.view.window?.rootViewController else {
            completion(.failure(RGAccountTokenError.unavailable))
            return
        }
        while let next = presenter.presentedViewController { presenter = next }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent(filename)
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
    }

    let content = RGSwiftUIView(legacyController: controller, manageSafeArea: true, content: {
        RGAccountTokenView(
            currentPeerId: currentPeerId,
            initialAlias: currentAlias,
            saveAlias: { [weak controller] newAlias in
                RGSimpleSettings.shared.setAccountAlias(newAlias, for: currentAccountId)
                let current = context.sharedContext.currentPresentationData.with { $0 }
                controller?.present(okUndoController("AccountToken.AliasSaved".i18n(current.strings.rgLanguageCode), current), in: .window(.root))
            },
            exportFile: { completion in
                let _ = (accountBackupData(postbox: context.account.postbox) |> take(1) |> deliverOnMainQueue).start(next: { backupData in
                    guard let backupData else {
                        completion(.failure(RGAccountTokenError.unavailable))
                        return
                    }
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        encoder.dateEncodingStrategy = .iso8601
                        let alias = RGSimpleSettings.shared.accountAlias(for: currentAccountId)
                        let payload = try encoder.encode(RGAccountTokenFile(alias: alias, backupData: backupData))
                        presentShareFile(payload, "TelegramPremium-Token-\(backupData.peerId).json", completion)
                    } catch {
                        completion(.failure(error))
                    }
                })
            },
            exportAllFile: { completion in
                let signal = context.sharedContext.activeAccountContexts
                |> take(1)
                |> mapToSignal { primaryAndAccounts -> Signal<[RGAccountTokenBatchEntry], NoError> in
                    let accounts = primaryAndAccounts.accounts
                    if accounts.isEmpty {
                        return .single([])
                    }
                    let signals = accounts.map { (recordId, accCtx, _) -> Signal<RGAccountTokenBatchEntry?, NoError> in
                        return accountBackupData(postbox: accCtx.account.postbox)
                        |> take(1)
                        |> map { backupData in
                            guard let backupData, isValidBackupData(backupData) else { return nil }
                            let alias = RGSimpleSettings.shared.accountAlias(for: recordId.int64)
                            return RGAccountTokenBatchEntry(alias: alias, backupData: backupData)
                        }
                    }
                    return combineLatest(signals) |> map { $0.compactMap { $0 } }
                }
                |> deliverOnMainQueue
                let _ = signal.start(next: { entries in
                    guard !entries.isEmpty else {
                        completion(.failure(RGAccountTokenError.unavailable))
                        return
                    }
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        encoder.dateEncodingStrategy = .iso8601
                        let payload = try encoder.encode(RGAccountTokenBatchFile(accounts: entries))
                        presentShareFile(payload, "TelegramPremium-AllTokens-\(entries.count).json", completion)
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
                        let alias = RGSimpleSettings.shared.accountAlias(for: currentAccountId)
                        let payload = try encoder.encode(RGAccountTokenFile(alias: alias, backupData: backupData))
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
                        let result = Result<[RGAccountTokenBatchEntry], Error> {
                            let rawData = try Data(contentsOf: url)
                            return try decodeAccountTokens(from: rawData)
                        }
                        try? FileManager.default.removeItem(at: url)
                        DispatchQueue.main.async {
                            completion(result)
                        }
                    }
                }
                controller?.present(picker, in: .window(.root))
            },
            addAccounts: { [weak controller] entries in
                let current = context.sharedContext.currentPresentationData.with { $0 }
                let lang = current.strings.rgLanguageCode
                let filtered = entries.filter { $0.backupData.peerId != currentPeerId }
                if filtered.isEmpty {
                    if let controller {
                        rgPresentSettingsMessage(context: context, controller: controller, titleKey: "AccountToken.ErrorTitle", text: "AccountToken.DuplicateError".i18n(lang))
                    }
                    return
                }
                let _ = (context.sharedContext.accountManager.transaction { transaction -> Int in
                    var maxOrder: Int32 = 0
                    var existingPeerIds = Set<Int64>()
                    for record in transaction.getRecords() {
                        for attribute in record.attributes {
                            if case let .sortOrder(sortOrder) = attribute {
                                maxOrder = max(maxOrder, sortOrder.order)
                            } else if case let .backupData(existingBackup) = attribute, let existingPeerId = existingBackup.data?.peerId {
                                existingPeerIds.insert(existingPeerId)
                            }
                        }
                    }
                    var lastNewId: AccountRecordId?
                    var importedCount = 0
                    for entry in filtered {
                        if existingPeerIds.contains(entry.backupData.peerId) {
                            continue
                        }
                        maxOrder += 1
                        let newId = transaction.createRecord([
                            .environment(AccountEnvironmentAttribute(environment: .production)),
                            .sortOrder(AccountSortOrderAttribute(order: maxOrder)),
                            .backupData(AccountBackupDataAttribute(data: entry.backupData))
                        ])
                        if let alias = entry.alias, !alias.isEmpty {
                            RGSimpleSettings.shared.setAccountAlias(alias, for: newId.int64)
                        }
                        existingPeerIds.insert(entry.backupData.peerId)
                        lastNewId = newId
                        importedCount += 1
                    }
                    if let lastNewId {
                        transaction.setCurrentId(lastNewId)
                    }
                    return importedCount
                } |> deliverOnMainQueue).start(next: { [weak controller] importedCount in
                    if importedCount == 0 {
                        if let controller {
                            rgPresentSettingsMessage(context: context, controller: controller, titleKey: "AccountToken.ErrorTitle", text: "AccountToken.DuplicateError".i18n(lang))
                        }
                    } else {
                        controller?.present(okUndoController("AccountToken.ImportSuccess".i18n(lang), current), in: .window(.root))
                    }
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
