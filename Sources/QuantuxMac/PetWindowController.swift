import AppKit
import Foundation

@MainActor
final class PetWindowController: NSWindowController, PetSpriteViewDelegate {
    var settingsProvider: () -> PetSettings = { PetSettings() }
    var onInteraction: (InteractionKind) -> Void = { _ in }
    var onOpenChat: (NSRect) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}
    var onToggleDoNotDisturb: () -> Void = {}
    var onQuit: () -> Void = {}
    var onFrameChanged: (NSRect) -> Void = { _ in }
    var onPlaySound: (ProceduralAudio.Effect) -> Void = { _ in }

    private let spriteSheet: SpriteSheet
    private let spriteView: PetSpriteView
    private let surfaceProvider: AccessibilityWindowProvider
    private let behaviorEngine = BehaviorEngine()
    private var random = SeededRandomNumberGenerator(seed: UInt64(Date().timeIntervalSince1970))
    private var timer: Timer?
    private var surfaces: [PlatformSurface] = []
    private var currentSurfaceID: String?
    private var currentClip: AnimationClip
    private var currentFrameIndex = 0
    private var frameAccumulator: TimeInterval = 0
    private var lastTick = Date()
    private var lastSurfaceRefresh = Date.distantPast
    private var lastInteraction = Date()
    private var nextDecision = Date()
    private var lastCursorChase = Date.distantPast
    private var horizontalSpeed: CGFloat = 0
    private var isDraggingPet = false
    private var dragOffset = CGPoint.zero
    private var jump: Jump?

    private struct Jump {
        let start: CGPoint
        let end: CGPoint
        let startedAt: Date
        let duration: TimeInterval
    }

    init(surfaceProvider: AccessibilityWindowProvider) throws {
        spriteSheet = try SpriteSheet()
        currentClip = spriteSheet.clip(named: "idle")
        spriteView = PetSpriteView(frame: .zero)
        self.surfaceProvider = surfaceProvider

        let size = CGSize(width: 144, height: 156)
        let panel = PetPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        panel.contentView = spriteView
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        super.init(window: panel)
        spriteView.delegate = self
        renderCurrentFrame()
    }

    required init?(coder: NSCoder) { nil }

    func start() {
        resizeForSettings()
        refreshSurfaces(force: true)
        placeInitially()
        window?.orderFrontRegardless()
        timer = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer!, forMode: .common)
        scheduleNextDecision(from: Date(), immediate: false)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func updateSettings() {
        resizeForSettings()
        if settingsProvider().isDoNotDisturb { transition(to: .idle) }
        refreshSurfaces(force: true)
    }

    func react(to emotion: Emotion) {
        switch emotion {
        case .neutral: transition(to: .idle)
        case .happy: setClip(named: "chatHappy")
        case .curious: setClip(named: "chatCurious")
        case .comforting: setClip(named: "chatComforting")
        case .surprised: setClip(named: "chatSurprised")
        }
    }

    func giveTreat() {
        onInteraction(.treat)
        transition(to: .eat)
        onPlaySound(.chirp)
    }

    @objc private func tick() {
        guard let panel = window else { return }
        let now = Date()
        let delta = min(0.1, now.timeIntervalSince(lastTick))
        lastTick = now
        refreshSurfaces(force: false)

        if !isDraggingPet {
            updateJump(at: now)
            if jump == nil { updateWalking(delta: delta) }
            followCurrentSurface()
        }
        updateAnimation(delta: delta)
        updateHitTesting(panel: panel)
        maybeChaseCursor(at: now)

        if now >= nextDecision, !isDraggingPet, jump == nil {
            chooseNextBehavior(at: now)
        }
        onFrameChanged(panel.frame)
    }

    private func updateAnimation(delta: TimeInterval) {
        frameAccumulator += delta
        let frameDuration = 1 / max(1, currentClip.fps)
        guard frameAccumulator >= frameDuration else { return }
        frameAccumulator.formTruncatingRemainder(dividingBy: frameDuration)
        let next = currentFrameIndex + 1
        if next >= currentClip.frames.count {
            currentFrameIndex = currentClip.loops ? 0 : currentClip.frames.count - 1
        } else {
            currentFrameIndex = next
        }
        renderCurrentFrame()
    }

    private func renderCurrentFrame() {
        guard !currentClip.frames.isEmpty,
              let frame = spriteSheet.frame(sheet: currentClip.sheet, row: currentClip.row, column: currentClip.frames[currentFrameIndex]) else { return }
        spriteView.display(frame, hitThreshold: currentClip.hitAlphaThreshold)
    }

    private func chooseNextBehavior(at now: Date) {
        let settings = settingsProvider()
        let context = BehaviorContext(
            intensity: settings.intensity,
            isDoNotDisturb: settings.isDoNotDisturb,
            hour: Calendar.current.component(.hour, from: now),
            secondsSinceInteraction: now.timeIntervalSince(lastInteraction)
        )
        let behavior = behaviorEngine.nextBehavior(context: context, using: &random)
        transition(to: behavior)
        scheduleNextDecision(from: now, immediate: false)
    }

    private func scheduleNextDecision(from date: Date, immediate: Bool) {
        let delay = immediate ? 0 : behaviorEngine.nextDecisionDelay(intensity: settingsProvider().intensity, using: &random)
        nextDecision = date.addingTimeInterval(delay)
    }

    private func transition(to behavior: PetBehavior) {
        let clipName: String
        switch behavior {
        case .walkLeft: clipName = "walkLeft"; horizontalSpeed = -78
        case .walkRight: clipName = "walkRight"; horizontalSpeed = 78
        case .look: clipName = "look"; horizontalSpeed = 0
        case .wave: clipName = "wave"; horizontalSpeed = 0
        case .happy: clipName = "happy"; horizontalSpeed = 0
        case .groom: clipName = "groom"; horizontalSpeed = 0
        case .eat: clipName = "eat"; horizontalSpeed = 0
        case .stand: clipName = "stand"; horizontalSpeed = 0
        case .held: clipName = "held"; horizontalSpeed = 0
        case .sleep: clipName = "sleep"; horizontalSpeed = 0
        case .pounce:
            clipName = "pounce"; horizontalSpeed = 0
            beginAutonomousJump()
        case .startled: clipName = "startleLand"; horizontalSpeed = 0
        case .idle: clipName = "idle"; horizontalSpeed = 0
        }
        setClip(named: clipName, preservingSpeed: true)
    }

    private func setClip(named clipName: String, preservingSpeed: Bool = false) {
        if !preservingSpeed { horizontalSpeed = 0 }
        currentClip = spriteSheet.clip(named: clipName)
        currentFrameIndex = 0
        frameAccumulator = 0
        renderCurrentFrame()
    }

    private func updateWalking(delta: TimeInterval) {
        guard horizontalSpeed != 0, let panel = window, let surface = currentSurface else { return }
        var origin = panel.frame.origin
        origin.x += horizontalSpeed * delta
        let minX = CGFloat(surface.rect.minX) - panel.frame.width * 0.08
        let maxX = CGFloat(surface.rect.maxX) - panel.frame.width * 0.92
        if origin.x <= minX {
            origin.x = minX
            transition(to: .walkRight)
        } else if origin.x >= maxX {
            origin.x = maxX
            transition(to: .walkLeft)
        }
        panel.setFrameOrigin(origin)
    }

    private func maybeChaseCursor(at now: Date) {
        let settings = settingsProvider()
        guard !settings.isDoNotDisturb, horizontalSpeed == 0, jump == nil,
              now.timeIntervalSince(lastCursorChase) >= 90,
              let panel = window else { return }
        let cursor = NSEvent.mouseLocation
        let dx = cursor.x - panel.frame.midX
        guard abs(dx) < 240, abs(cursor.y - panel.frame.midY) < 180 else { return }
        lastCursorChase = now
        transition(to: dx < 0 ? .walkLeft : .walkRight)
        nextDecision = now.addingTimeInterval(2.2)
    }

    private func refreshSurfaces(force: Bool) {
        let now = Date()
        guard force || now.timeIntervalSince(lastSurfaceRefresh) >= 0.5 else { return }
        lastSurfaceRefresh = now
        surfaces = surfaceProvider.surfaces(includeWindows: settingsProvider().windowInteractionEnabled)
        if currentSurface == nil, let panel = window {
            currentSurfaceID = bestSurface(forX: panel.frame.midX, belowY: panel.frame.midY)?.id
        }
    }

    private var currentSurface: PlatformSurface? {
        surfaces.first { $0.id == currentSurfaceID }
    }

    private func placeInitially() {
        guard let panel = window else { return }
        let screen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? .zero
        let x = screen.maxX - panel.frame.width - 36
        currentSurfaceID = bestSurface(forX: x + panel.frame.width / 2, belowY: screen.maxY)?.id
        let y = platformY(currentSurface) - panel.frame.height * currentClip.groundAnchor
        panel.setFrameOrigin(CGPoint(x: x, y: y))
    }

    private func followCurrentSurface() {
        guard jump == nil, !isDraggingPet, let panel = window else { return }
        guard let surface = currentSurface else {
            currentSurfaceID = bestSurface(forX: panel.frame.midX, belowY: panel.frame.minY)?.id
            return
        }
        let desiredY = platformY(surface) - panel.frame.height * currentClip.groundAnchor
        if abs(panel.frame.minY - desiredY) > 1 {
            panel.setFrameOrigin(CGPoint(x: panel.frame.minX, y: desiredY))
        }
    }

    private func platformY(_ surface: PlatformSurface?) -> CGFloat {
        guard let surface else { return NSScreen.main?.visibleFrame.minY ?? 0 }
        return surface.kind == .windowTop ? CGFloat(surface.rect.maxY) : CGFloat(surface.rect.minY)
    }

    private func bestSurface(forX x: CGFloat, belowY y: CGFloat) -> PlatformSurface? {
        let candidates = surfaces.filter { surface in
            x >= surface.rect.minX - 10 && x <= surface.rect.maxX + 10 && platformY(surface) <= y + 30
        }
        return candidates.max { platformY($0) < platformY($1) }
            ?? surfaces.first(where: { $0.kind == .screenFloor && x >= $0.rect.minX && x <= $0.rect.maxX })
            ?? surfaces.first
    }

    private func beginAutonomousJump() {
        guard let panel = window else { return }
        let candidates = surfaces.filter {
            $0.id != currentSurfaceID
                && abs(platformY($0) - panel.frame.minY) < 260
                && abs(CGFloat($0.rect.minX) - panel.frame.minX) < 480
        }
        let destination = candidates.randomElement(using: &random) ?? currentSurface
        guard let destination else { return }
        let minX = CGFloat(destination.rect.minX)
        let maxX = max(minX, CGFloat(destination.rect.maxX) - panel.frame.width)
        let endX = CGFloat.random(in: minX...maxX, using: &random)
        let endY = platformY(destination) - panel.frame.height * currentClip.groundAnchor
        currentSurfaceID = destination.id
        jump = Jump(start: panel.frame.origin, end: CGPoint(x: endX, y: endY), startedAt: Date(), duration: 0.72)
    }

    private func updateJump(at now: Date) {
        guard let jump, let panel = window else { return }
        let progress = min(1, now.timeIntervalSince(jump.startedAt) / jump.duration)
        let x = jump.start.x + (jump.end.x - jump.start.x) * progress
        let linearY = jump.start.y + (jump.end.y - jump.start.y) * progress
        let arc = sin(.pi * progress) * 58
        panel.setFrameOrigin(CGPoint(x: x, y: linearY + arc))
        if progress >= 1 {
            self.jump = nil
            onPlaySound(.landing)
            transition(to: .idle)
        }
    }

    private func resizeForSettings() {
        guard let panel = window else { return }
        let scale = max(0.75, min(1.5, settingsProvider().sizeScale))
        let newSize = CGSize(width: 144 * scale, height: 156 * scale)
        var frame = panel.frame
        frame.origin.x += (frame.width - newSize.width) / 2
        frame.size = newSize
        panel.setFrame(frame, display: true)
        spriteView.frame = NSRect(origin: .zero, size: newSize)
    }

    private func updateHitTesting(panel: NSWindow) {
        let cursor = NSEvent.mouseLocation
        guard panel.frame.contains(cursor) else {
            panel.ignoresMouseEvents = true
            return
        }
        let local = CGPoint(x: cursor.x - panel.frame.minX, y: panel.frame.maxY - cursor.y)
        panel.ignoresMouseEvents = !spriteView.isOpaque(atWindowPoint: local)
    }

    func petViewDidSingleClick(_ view: PetSpriteView) {
        lastInteraction = Date()
        onInteraction(.pet)
        transition(to: .wave)
        onPlaySound(.purr)
    }

    func petViewDidDoubleClick(_ view: PetSpriteView) {
        lastInteraction = Date()
        horizontalSpeed = 0
        transition(to: .look)
        if let frame = window?.frame { onOpenChat(frame) }
    }

    func petView(_ view: PetSpriteView, draggedTo screenPoint: CGPoint) {
        guard let panel = window else { return }
        if !isDraggingPet {
            isDraggingPet = true
            dragOffset = CGPoint(x: screenPoint.x - panel.frame.minX, y: screenPoint.y - panel.frame.minY)
            transition(to: .held)
        }
        panel.setFrameOrigin(CGPoint(x: screenPoint.x - dragOffset.x, y: screenPoint.y - dragOffset.y))
    }

    func petViewDidEndDragging(_ view: PetSpriteView, at screenPoint: CGPoint) {
        guard let panel = window else { return }
        isDraggingPet = false
        lastInteraction = Date()
        onInteraction(.drag)
        refreshSurfaces(force: true)
        let surface = bestSurface(forX: panel.frame.midX, belowY: panel.frame.minY + 30)
        currentSurfaceID = surface?.id
        let endY = platformY(surface) - panel.frame.height * currentClip.groundAnchor
        transition(to: .startled)
        jump = Jump(start: panel.frame.origin, end: CGPoint(x: panel.frame.minX, y: endY), startedAt: Date(), duration: 0.45)
    }

    func petView(_ view: PetSpriteView, showMenuFor event: NSEvent) {
        let menu = NSMenu()
        let treat = NSMenuItem(title: L10n.text("给零食", "Give Treat"), action: #selector(menuTreat), keyEquivalent: "")
        treat.target = self
        menu.addItem(treat)
        let dndTitle = settingsProvider().isDoNotDisturb ? L10n.text("关闭勿扰", "Disable Do Not Disturb") : L10n.text("开启勿扰", "Enable Do Not Disturb")
        let dnd = NSMenuItem(title: dndTitle, action: #selector(menuDND), keyEquivalent: "")
        dnd.target = self
        menu.addItem(dnd)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: L10n.text("设置…", "Settings…"), action: #selector(menuSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        let quit = NSMenuItem(title: L10n.text("退出 Quantux", "Quit Quantux"), action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    @objc private func menuTreat() { giveTreat() }
    @objc private func menuDND() { onToggleDoNotDisturb() }
    @objc private func menuSettings() { onOpenSettings() }
    @objc private func menuQuit() { onQuit() }
}
