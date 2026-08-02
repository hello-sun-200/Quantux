import AppKit
import Combine
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published private(set) var profile: PetProfile
    @Published private(set) var recentTurns: [ChatTurn]
    @Published private(set) var memories: [MemoryNote]
    @Published private(set) var hasAPIKey: Bool
    @Published private(set) var accessibilityTrusted: Bool
    @Published var settings: PetSettings

    let keychain = KeychainStore()
    let deepSeek: DeepSeekService
    private let repository = StateRepository()
    private let surfaceProvider = AccessibilityWindowProvider()
    private let audio = ProceduralAudio()
    private var petController: PetWindowController?
    private var chatController: ChatWindowController?
    private var hasStarted = false

    private init() {
        let snapshot = repository.load()
        profile = snapshot.profile
        settings = snapshot.settings
        recentTurns = snapshot.recentTurns
        memories = snapshot.memories
        hasAPIKey = keychain.read() != nil
        accessibilityTrusted = surfaceProvider.isTrusted
        deepSeek = DeepSeekService(keychain: keychain)
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        do {
            let pet = try PetWindowController(surfaceProvider: surfaceProvider)
            pet.settingsProvider = { [weak self] in self?.settings ?? PetSettings() }
            pet.onInteraction = { [weak self] interaction in self?.record(interaction) }
            pet.onOpenChat = { [weak self] anchor in self?.openChat(anchor: anchor) }
            pet.onOpenSettings = { [weak self] in self?.openSettings() }
            pet.onToggleDoNotDisturb = { [weak self] in self?.toggleDoNotDisturb() }
            pet.onQuit = { NSApp.terminate(nil) }
            pet.onFrameChanged = { [weak self] frame in self?.chatController?.updateAnchor(frame) }
            pet.onPlaySound = { [weak self] effect in self?.play(effect) }
            petController = pet
            pet.start()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = L10n.text("Quantux 无法加载动作素材", "Quantux could not load its animation assets")
            alert.runModal()
        }
        accessibilityTrusted = surfaceProvider.isTrusted
        showAccessibilityOnboardingIfNeeded()
    }

    func shutdown() {
        petController?.stop()
        persist()
    }

    func updateSettings(_ mutation: (inout PetSettings) -> Void) {
        var value = settings
        mutation(&value)
        settings = value
        persist()
        petController?.updateSettings()
    }

    func requestAccessibility() {
        _ = surfaceProvider.requestPermission()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            self.accessibilityTrusted = self.surfaceProvider.isTrusted
            self.petController?.updateSettings()
        }
    }

    func refreshAccessibility() {
        accessibilityTrusted = surfaceProvider.isTrusted
        petController?.updateSettings()
    }

    func record(_ interaction: InteractionKind) {
        profile.record(interaction)
        persist()
    }

    func giveTreat() {
        petController?.giveTreat()
    }

    func openChatFromMenu() {
        openChat(anchor: petController?.window?.frame ?? NSScreen.main?.visibleFrame ?? .zero)
    }

    func openChat(anchor: NSRect) {
        if chatController == nil {
            chatController = ChatWindowController(model: ChatViewModel(appModel: self))
        }
        chatController?.show(anchor: anchor)
    }

    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    func toggleDoNotDisturb() {
        updateSettings { $0.isDoNotDisturb.toggle() }
    }

    func saveAPIKey(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let saved = keychain.save(trimmed)
        hasAPIKey = keychain.read() != nil
        return saved
    }

    func deleteAPIKey() {
        keychain.delete()
        hasAPIKey = false
    }

    func appendTurn(_ turn: ChatTurn) {
        recentTurns.append(turn)
        recentTurns = Array(recentTurns.suffix(12))
        persist()
    }

    func remember(_ turn: ChatTurn) {
        guard turn.role == .user,
              !memories.contains(where: { $0.content == turn.content }) else { return }
        memories.append(MemoryNote(content: turn.content))
        memories = Array(memories.suffix(8))
        persist()
    }

    func deleteMemory(_ id: UUID) {
        memories.removeAll { $0.id == id }
        persist()
    }

    func clearConversationAndMemories() {
        recentTurns = []
        memories = []
        persist()
    }

    func react(to emotion: Emotion) {
        petController?.react(to: emotion)
    }

    func setLaunchAtLogin(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
        updateSettings { $0.launchAtLogin = enabled }
    }

    private func play(_ effect: ProceduralAudio.Effect) {
        guard settings.soundEnabled else { return }
        audio.play(effect, volume: settings.soundVolume)
    }

    private func showAccessibilityOnboardingIfNeeded() {
        guard ProcessInfo.processInfo.environment["QUANTUX_SMOKE_TEST"] != "1",
              settings.windowInteractionEnabled,
              !accessibilityTrusted,
              !UserDefaults.standard.bool(forKey: "didShowAccessibilityOnboarding") else { return }

        UserDefaults.standard.set(true, forKey: "didShowAccessibilityOnboarding")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.text("让 Quantux 在窗口上散步？", "Let Quantux walk on windows?")
            alert.informativeText = L10n.text(
                "开启辅助功能后，Quantux 只读取当前应用窗口的位置、大小和最小化状态，用来把窗口边缘当作落脚点；不会读取窗口标题、屏幕内容或键盘输入。你也可以稍后在设置中开启。",
                "With Accessibility enabled, Quantux only reads the front app window's position, size, and minimized state to use window edges as platforms. It does not read window titles, screen contents, or keyboard input. You can enable this later in Settings."
            )
            alert.addButton(withTitle: L10n.text("开启辅助功能", "Enable Accessibility"))
            alert.addButton(withTitle: L10n.text("暂不", "Not Now"))
            if alert.runModal() == .alertFirstButtonReturn {
                self.requestAccessibility()
            }
        }
    }

    private func persist() {
        repository.save(PetSnapshot(profile: profile, settings: settings, recentTurns: recentTurns, memories: memories))
    }
}
