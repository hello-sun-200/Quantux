import Foundation

public enum BehaviorIntensity: String, Codable, CaseIterable, Sendable {
    case quiet
    case balanced
    case lively
}

public enum InteractionKind: String, Codable, CaseIterable, Sendable {
    case pet
    case chat
    case treat
    case drag
}

public struct PetSettings: Codable, Equatable, Sendable {
    public var nickname: String
    public var sizeScale: Double
    public var intensity: BehaviorIntensity
    public var windowInteractionEnabled: Bool
    public var soundEnabled: Bool
    public var soundVolume: Double
    public var launchAtLogin: Bool
    public var isDoNotDisturb: Bool

    public init(
        nickname: String = "Quantux",
        sizeScale: Double = 1,
        intensity: BehaviorIntensity = .balanced,
        windowInteractionEnabled: Bool = true,
        soundEnabled: Bool = false,
        soundVolume: Double = 0.35,
        launchAtLogin: Bool = false,
        isDoNotDisturb: Bool = false
    ) {
        self.nickname = nickname
        self.sizeScale = sizeScale
        self.intensity = intensity
        self.windowInteractionEnabled = windowInteractionEnabled
        self.soundEnabled = soundEnabled
        self.soundVolume = soundVolume
        self.launchAtLogin = launchAtLogin
        self.isDoNotDisturb = isDoNotDisturb
    }
}

public struct PetProfile: Codable, Equatable, Sendable {
    public var id: UUID
    public var adoptedAt: Date
    public var bondPoints: Int
    public var interactionCounts: [InteractionKind: Int]
    public var lastActiveAt: Date

    public init(
        id: UUID = UUID(),
        adoptedAt: Date = Date(),
        bondPoints: Int = 0,
        interactionCounts: [InteractionKind: Int] = [:],
        lastActiveAt: Date = Date()
    ) {
        self.id = id
        self.adoptedAt = adoptedAt
        self.bondPoints = bondPoints
        self.interactionCounts = interactionCounts
        self.lastActiveAt = lastActiveAt
    }

    public mutating func record(_ interaction: InteractionKind, at date: Date = Date()) {
        interactionCounts[interaction, default: 0] += 1
        let gain: Int
        switch interaction {
        case .pet: gain = 1
        case .drag: gain = 1
        case .chat: gain = 2
        case .treat: gain = 3
        }
        bondPoints += gain
        lastActiveAt = date
    }

    public var daysTogether: Int {
        max(1, (Calendar.current.dateComponents([.day], from: adoptedAt, to: Date()).day ?? 0) + 1)
    }
}

public enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
}

public struct ChatTurn: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var role: ChatRole
    public var content: String
    public var createdAt: Date

    public init(id: UUID = UUID(), role: ChatRole, content: String, createdAt: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.createdAt = createdAt
    }
}

public struct MemoryNote: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var content: String
    public var createdAt: Date

    public init(id: UUID = UUID(), content: String, createdAt: Date = Date()) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
    }
}

public enum Emotion: String, Codable, CaseIterable, Sendable {
    case neutral
    case happy
    case curious
    case comforting
    case surprised
}

public struct PetReply: Codable, Equatable, Sendable {
    public var reply: String
    public var emotion: Emotion

    public init(reply: String, emotion: Emotion) {
        self.reply = reply
        self.emotion = emotion
    }
}

/// Parses DeepSeek output defensively. The visible reply must never depend on
/// the model producing perfectly structured JSON.
public enum PetReplyParser {
    public static func parse(_ raw: String) -> PetReply? {
        let content = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return nil }

        if let data = content.data(using: .utf8),
           let object = try? JSONDecoder().decode(JSONReply.self, from: data),
           !object.reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return PetReply(
                reply: String(object.reply.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600)),
                emotion: Emotion(rawValue: object.emotion ?? "") ?? .neutral
            )
        }

        // Preferred wire format: [happy] Hello. The marker is optional so a
        // perfectly useful natural-language answer is never discarded.
        if content.first == "[", let closing = content.firstIndex(of: "]") {
            let tagStart = content.index(after: content.startIndex)
            let tag = String(content[tagStart..<closing]).lowercased()
            let replyStart = content.index(after: closing)
            let reply = content[replyStart...].trimmingCharacters(in: .whitespacesAndNewlines)
            if let emotion = Emotion(rawValue: tag), !reply.isEmpty {
                return PetReply(reply: String(reply.prefix(600)), emotion: emotion)
            }
        }

        return PetReply(reply: String(content.prefix(600)), emotion: .neutral)
    }

    private struct JSONReply: Decodable {
        var reply: String
        var emotion: String?
    }
}

public enum SearchIntent {
    public static func matches(_ text: String) -> Bool {
        let normalized = text.lowercased()
        let explicitPhrases = [
            "搜索", "搜一下", "查一下", "帮我查", "检索", "网上找", "联网查",
            "最新", "新闻", "官网", "来源",
            "search", "look up", "find online", "latest", "current", "news", "source"
        ]
        return explicitPhrases.contains { normalized.contains($0) }
    }
}

public struct PetSnapshot: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var profile: PetProfile
    public var settings: PetSettings
    public var recentTurns: [ChatTurn]
    public var memories: [MemoryNote]

    public init(
        schemaVersion: Int = 1,
        profile: PetProfile = PetProfile(),
        settings: PetSettings = PetSettings(),
        recentTurns: [ChatTurn] = [],
        memories: [MemoryNote] = []
    ) {
        self.schemaVersion = schemaVersion
        self.profile = profile
        self.settings = settings
        self.recentTurns = Array(recentTurns.suffix(12))
        self.memories = Array(memories.suffix(8))
    }
}

public enum PetBehavior: String, Codable, CaseIterable, Sendable {
    case idle
    case look
    case wave
    case groom
    case stand
    case sleep
    case walkLeft
    case walkRight
    case pounce
    case held
    case happy
    case eat
    case startled
}

public struct AnimationClip: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var sheet: String
    public var row: Int
    public var frames: [Int]
    public var fps: Double
    public var loops: Bool
    public var groundAnchor: Double
    public var hitAlphaThreshold: Double

    public init(
        id: String,
        sheet: String = "quantux",
        row: Int,
        frames: [Int],
        fps: Double,
        loops: Bool,
        groundAnchor: Double = 0.1,
        hitAlphaThreshold: Double = 0.08
    ) {
        self.id = id
        self.sheet = sheet
        self.row = row
        self.frames = frames
        self.fps = fps
        self.loops = loops
        self.groundAnchor = groundAnchor
        self.hitAlphaThreshold = hitAlphaThreshold
    }
}

public struct AnimationManifest: Codable, Equatable, Sendable {
    public var columns: Int
    public var rows: Int
    public var cellWidth: Int
    public var cellHeight: Int
    public var clips: [AnimationClip]

    public init(columns: Int, rows: Int, cellWidth: Int, cellHeight: Int, clips: [AnimationClip]) {
        self.columns = columns
        self.rows = rows
        self.cellWidth = cellWidth
        self.cellHeight = cellHeight
        self.clips = clips
    }

    public func clip(named name: String) -> AnimationClip? {
        clips.first { $0.id == name }
    }
}

public struct SurfaceRect: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
}

public enum PlatformSurfaceKind: String, Codable, Sendable {
    case screenFloor
    case windowTop
}

public struct PlatformSurface: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var rect: SurfaceRect
    public var kind: PlatformSurfaceKind

    public init(id: String, rect: SurfaceRect, kind: PlatformSurfaceKind) {
        self.id = id
        self.rect = rect
        self.kind = kind
    }
}

public protocol ChatProvider: Sendable {
    func reply(to turns: [ChatTurn], memories: [MemoryNote], petName: String) async throws -> PetReply
}
