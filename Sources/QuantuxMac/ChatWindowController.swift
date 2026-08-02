import AppKit
import SwiftUI

@MainActor
final class ChatPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ChatWindowController: NSWindowController {
    private let model: ChatViewModel
    private let hostingController: NSHostingController<ChatView>
    private var lastAnchor = NSRect.zero

    init(model: ChatViewModel) {
        self.model = model
        hostingController = NSHostingController(rootView: ChatView(model: model, onClose: {}))
        let panel = ChatPanel(
            contentRect: NSRect(x: 0, y: 0, width: 370, height: 320),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        panel.contentViewController = hostingController
        panel.isReleasedWhenClosed = false
        super.init(window: panel)
        hostingController.rootView = ChatView(model: model) { [weak self] in self?.hide() }
    }

    required init?(coder: NSCoder) { nil }

    func show(anchor: NSRect) {
        lastAnchor = anchor
        position(near: anchor)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func updateAnchor(_ anchor: NSRect) {
        lastAnchor = anchor
        guard window?.isVisible == true else { return }
        position(near: anchor)
    }

    func hide() {
        model.cancel()
        window?.orderOut(nil)
    }

    private func position(near anchor: NSRect) {
        guard let panel = window else { return }
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        var origin = CGPoint(x: anchor.midX - panel.frame.width / 2, y: anchor.maxY + 10)
        if origin.y + panel.frame.height > visible.maxY {
            origin.y = anchor.minY - panel.frame.height - 8
        }
        origin.x = max(visible.minX + 8, min(origin.x, visible.maxX - panel.frame.width - 8))
        origin.y = max(visible.minY + 8, min(origin.y, visible.maxY - panel.frame.height - 8))
        panel.setFrameOrigin(origin)
    }
}

struct ChatView: View {
    @ObservedObject var model: ChatViewModel
    @ObservedObject private var appModel = AppModel.shared
    var onClose: () -> Void
    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "pawprint.fill").foregroundStyle(.yellow)
                Text(appModel.settings.nickname).font(.headline)
                Spacer()
                Button(action: onClose) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if appModel.recentTurns.isEmpty {
                            Text(L10n.text("想聊点什么？我在听。", "What would you like to talk about?"))
                                .foregroundStyle(.secondary)
                                .padding(.top, 32)
                        }
                        ForEach(appModel.recentTurns) { turn in
                            HStack {
                                if turn.role == .user { Spacer(minLength: 40) }
                                Text(turn.content)
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(turn.role == .user ? Color.yellow.opacity(0.25) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                                    .contextMenu {
                                        if turn.role == .user {
                                            Button(L10n.text("让 Quantux 记住", "Let Quantux remember")) {
                                                appModel.remember(turn)
                                            }
                                        }
                                    }
                                if turn.role == .assistant { Spacer(minLength: 40) }
                            }
                            .id(turn.id)
                        }
                        if model.isLoading {
                            HStack { ProgressView().controlSize(.small); Text("…"); Spacer() }
                        }
                    }
                }
                .onChange(of: appModel.recentTurns.count) {
                    if let id = appModel.recentTurns.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }

            if let error = model.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .bottom) {
                TextField(L10n.text("和 Quantux 说点什么…", "Message Quantux…"), text: $model.input, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .focused($isInputFocused)
                    .onSubmit { model.send() }
                Button(action: model.send) { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                    .buttonStyle(.plain)
                    .disabled(model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isLoading)
            }
        }
        .padding(14)
        .frame(width: 370, height: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.2)))
        .onAppear { isInputFocused = true }
        .onExitCommand(perform: onClose)
    }
}
