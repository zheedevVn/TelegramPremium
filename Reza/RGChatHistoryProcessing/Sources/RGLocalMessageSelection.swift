import Postbox
import SwiftSignalKit
import TelegramCore

// MARK: Regram — Select From Author selects all locally stored, non-service messages (no 500-message cap).
public func rgLocalMessageIdsForAuthor(account: Account, peerId: EnginePeer.Id, authorId: EnginePeer.Id, threadId: Int64?, limit: Int? = nil) -> Signal<[EngineMessage.Id], NoError> {
    return account.postbox.transaction { transaction -> [EngineMessage.Id] in
        var result: [EngineMessage.Id] = []
        transaction.withAllMessages(peerId: peerId, reversed: true, { message in
            if let limit, result.count >= limit { return false }
            guard message.author?.id == authorId else { return true }
            if let threadId, message.threadId != threadId { return true }
            guard !message.media.contains(where: { $0 is TelegramMediaAction }) else { return true }
            result.append(message.id)
            return true
        })
        return result
    }
}
