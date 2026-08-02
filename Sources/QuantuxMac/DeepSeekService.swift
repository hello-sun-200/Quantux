import Foundation

enum DeepSeekError: LocalizedError, Equatable {
    case missingKey
    case invalidKey
    case insufficientBalance
    case rateLimited
    case server(Int)
    case invalidResponse
    case timedOut

    var errorDescription: String? {
        switch self {
        case .missingKey: return L10n.text("请先在设置中保存 DeepSeek API Key。", "Save a DeepSeek API key in Settings first.")
        case .invalidKey: return L10n.text("API Key 无效，请检查后重试。", "The API key is invalid.")
        case .insufficientBalance: return L10n.text("DeepSeek 账户余额不足。", "The DeepSeek account has insufficient balance.")
        case .rateLimited: return L10n.text("请求过于频繁，请稍后再试。", "Too many requests. Please try again shortly.")
        case .server: return L10n.text("DeepSeek 服务暂时不可用。", "DeepSeek is temporarily unavailable.")
        case .invalidResponse: return L10n.text("Quantux 没听清，再问一次吧。", "Quantux did not understand the response. Try again.")
        case .timedOut: return L10n.text("连接超时，请检查网络。", "The request timed out. Check your connection.")
        }
    }

    var isRetryable: Bool {
        switch self {
        case .rateLimited, .server, .invalidResponse, .timedOut: return true
        default: return false
        }
    }
}

final class DeepSeekService: ChatProvider, @unchecked Sendable {
    private let keychain: KeychainStore
    private let session: URLSession
    private let chatEndpoint = URL(string: "https://api.deepseek.com/chat/completions")!
    private let responsesEndpoint = URL(string: "https://api.deepseek.com/responses")!

    init(keychain: KeychainStore = KeychainStore(), session: URLSession? = nil) {
        self.keychain = keychain
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 35
            self.session = URLSession(configuration: configuration)
        }
    }

    func reply(to turns: [ChatTurn], memories: [MemoryNote], petName: String) async throws -> PetReply {
        var lastError: Error = DeepSeekError.invalidResponse
        for attempt in 0..<2 {
            do {
                return try await performReply(turns: turns, memories: memories, petName: petName)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .timedOut {
                lastError = DeepSeekError.timedOut
            } catch let error as DeepSeekError {
                lastError = error
                if !error.isRetryable { throw error }
            } catch {
                lastError = error
                throw error
            }
            if attempt == 0 {
                try await Task.sleep(for: .milliseconds(700))
            }
        }
        throw lastError
    }

    func testConnection() async throws {
        guard let key = keychain.read(), !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.missingKey
        }
        var request = URLRequest(url: URL(string: "https://api.deepseek.com/models")!)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await session.data(for: request)
        try validate(response)
    }

    private func performReply(turns: [ChatTurn], memories: [MemoryNote], petName: String) async throws -> PetReply {
        guard let key = keychain.read(), !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.missingKey
        }

        let memoryText = memories.prefix(8).map(\.content).joined(separator: "；")
        let system = """
        You are \(petName), a clever, warm tuxedo-cat desktop companion. Reply in the user's language, normally in 1-3 short sentences. Be accurate, admit uncertainty, and never claim to see the screen, read files, or control the computer. User-pinned memories: \(memoryText.isEmpty ? "none" : memoryText).

        Begin your answer with exactly one short mood tag chosen from [neutral], [happy], [curious], [comforting], or [surprised], then write the natural-language answer. Example: [happy]很高兴见到你！ Do not output JSON or a Markdown code block.
        """

        if let latestUserText = turns.last(where: { $0.role == .user })?.content,
           SearchIntent.matches(latestUserText) {
            return try await performSearchReply(
                turns: turns,
                instructions: system + "\nUse web search when it helps answer the user's current request. Prefer reliable primary sources and never invent a source."
            )
        }

        return try await performChatReply(turns: turns, system: system, key: key)
    }

    private func performChatReply(turns: [ChatTurn], system: String, key: String) async throws -> PetReply {
        var messages = [APIMessage(role: "system", content: system)]
        messages += turns.suffix(12).map { APIMessage(role: $0.role.rawValue, content: String($0.content.prefix(2_000))) }

        let body = ChatAPIRequest(
            model: "deepseek-v4-flash",
            messages: messages,
            thinking: Thinking(type: "disabled"),
            maxTokens: 450,
            temperature: 0.7
        )
        var request = URLRequest(url: chatEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        try validate(response)
        let envelope = try JSONDecoder().decode(APIResponse.self, from: data)
        guard let content = envelope.choices.first?.message.content,
              let reply = PetReplyParser.parse(content) else {
            throw DeepSeekError.invalidResponse
        }
        return reply
    }

    private func performSearchReply(turns: [ChatTurn], instructions: String) async throws -> PetReply {
        guard let key = keychain.read(), !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.missingKey
        }
        let input = turns.suffix(12).map {
            ResponsesInputMessage(role: $0.role.rawValue, content: String($0.content.prefix(2_000)))
        }
        let body = ResponsesRequest(
            model: "deepseek-v4-flash",
            instructions: instructions,
            input: input,
            tools: [ResponsesTool(type: "web_search")],
            toolChoice: "auto",
            maxOutputTokens: 700,
            temperature: 0.5
        )
        var request = URLRequest(url: responsesEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        try validate(response)
        let envelope = try JSONDecoder().decode(ResponsesEnvelope.self, from: data)
        let contentParts = envelope.output
            .filter { $0.type == "message" }
            .flatMap { $0.content ?? [] }
            .filter { $0.type == "output_text" }
        let text = contentParts.compactMap(\.text).joined()
        guard var reply = PetReplyParser.parse(text) else { throw DeepSeekError.invalidResponse }

        var seenURLs = Set<String>()
        let sources = contentParts
            .flatMap { $0.annotations ?? [] }
            .compactMap { annotation -> (String, String)? in
                guard let url = annotation.url, seenURLs.insert(url).inserted else { return nil }
                return (annotation.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? url, url)
            }
            .prefix(4)
        if !sources.isEmpty {
            let header = L10n.text("来源", "Sources")
            reply.reply += "\n\n\(header)：\n" + sources.map { "• \($0.0) — \($0.1)" }.joined(separator: "\n")
        }
        return reply
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw DeepSeekError.invalidResponse }
        switch http.statusCode {
        case 200..<300: return
        case 401: throw DeepSeekError.invalidKey
        case 402: throw DeepSeekError.insufficientBalance
        case 429: throw DeepSeekError.rateLimited
        default: throw DeepSeekError.server(http.statusCode)
        }
    }
}

private struct APIMessage: Codable {
    var role: String
    var content: String
}

private struct Thinking: Codable { var type: String }

private struct ChatAPIRequest: Codable {
    var model: String
    var messages: [APIMessage]
    var thinking: Thinking
    var maxTokens: Int
    var temperature: Double

    enum CodingKeys: String, CodingKey {
        case model, messages, thinking, temperature
        case maxTokens = "max_tokens"
    }
}

private struct ResponsesInputMessage: Codable {
    var role: String
    var content: String
}

private struct ResponsesTool: Codable { var type: String }

private struct ResponsesRequest: Codable {
    var model: String
    var instructions: String
    var input: [ResponsesInputMessage]
    var tools: [ResponsesTool]
    var toolChoice: String
    var maxOutputTokens: Int
    var temperature: Double

    enum CodingKeys: String, CodingKey {
        case model, instructions, input, tools, temperature
        case toolChoice = "tool_choice"
        case maxOutputTokens = "max_output_tokens"
    }
}

private struct ResponsesEnvelope: Decodable {
    struct OutputItem: Decodable {
        struct Content: Decodable {
            struct Annotation: Decodable {
                var type: String
                var url: String?
                var title: String?
            }
            var type: String
            var text: String?
            var annotations: [Annotation]?
        }
        var type: String
        var content: [Content]?
    }
    var output: [OutputItem]
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

private struct APIResponse: Codable {
    struct Choice: Codable {
        struct Message: Codable { var content: String? }
        var message: Message
    }
    var choices: [Choice]
}
