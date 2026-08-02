import Foundation

@MainActor
final class ChatViewModel: ObservableObject {
    let appModel: AppModel
    @Published var input = ""
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    private var requestTask: Task<Void, Never>?

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func send() {
        let message = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !isLoading else { return }
        input = ""
        errorMessage = nil
        let turn = ChatTurn(role: .user, content: String(message.prefix(2_000)))
        appModel.appendTurn(turn)
        isLoading = true

        requestTask = Task { [weak self] in
            guard let self else { return }
            do {
                let reply = try await appModel.deepSeek.reply(
                    to: appModel.recentTurns,
                    memories: appModel.memories,
                    petName: appModel.settings.nickname
                )
                guard !Task.isCancelled else { return }
                appModel.appendTurn(ChatTurn(role: .assistant, content: reply.reply))
                appModel.record(.chat)
                appModel.react(to: reply.emotion)
            } catch is CancellationError {
                // Closing the bubble intentionally cancels the request.
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
        }
    }

    func cancel() {
        requestTask?.cancel()
        requestTask = nil
        isLoading = false
    }
}
