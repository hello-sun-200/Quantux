import SwiftUI

struct SettingsView: View {
    @ObservedObject private var model = AppModel.shared
    @State private var apiKey = ""
    @State private var apiStatus = ""
    @State private var loginError = ""

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label(L10n.text("通用", "General"), systemImage: "pawprint") }
            chatTab
                .tabItem { Label(L10n.text("对话", "Chat"), systemImage: "bubble.left.and.bubble.right") }
            aboutTab
                .tabItem { Label(L10n.text("关于", "About"), systemImage: "info.circle") }
        }
        .frame(width: 500, height: 470)
        .padding()
    }

    private var generalTab: some View {
        Form {
            TextField(L10n.text("昵称", "Nickname"), text: binding(\.nickname))
            Picker(L10n.text("活跃程度", "Activity"), selection: binding(\.intensity)) {
                Text(L10n.text("安静", "Quiet")).tag(BehaviorIntensity.quiet)
                Text(L10n.text("活泼但不打扰", "Balanced")).tag(BehaviorIntensity.balanced)
                Text(L10n.text("很活泼", "Lively")).tag(BehaviorIntensity.lively)
            }
            HStack {
                Text(L10n.text("大小", "Size"))
                Slider(value: binding(\.sizeScale), in: 0.75...1.5, step: 0.25)
                Text("\(Int(model.settings.sizeScale * 100))%").monospacedDigit().frame(width: 45)
            }
            Toggle(L10n.text("在前台窗口边缘活动", "Use front-window edges"), isOn: binding(\.windowInteractionEnabled))
            HStack {
                Label(
                    model.accessibilityTrusted ? L10n.text("辅助功能权限已开启", "Accessibility enabled") : L10n.text("未开启辅助功能权限", "Accessibility not enabled"),
                    systemImage: model.accessibilityTrusted ? "checkmark.shield.fill" : "exclamationmark.shield"
                )
                Spacer()
                Button(model.accessibilityTrusted ? L10n.text("重新检查", "Recheck") : L10n.text("开启…", "Enable…")) {
                    model.accessibilityTrusted ? model.refreshAccessibility() : model.requestAccessibility()
                }
            }
            Toggle(L10n.text("勿扰模式", "Do Not Disturb"), isOn: binding(\.isDoNotDisturb))
            Toggle(L10n.text("启用像素音效", "Enable pixel sounds"), isOn: binding(\.soundEnabled))
            if model.settings.soundEnabled {
                HStack {
                    Text(L10n.text("音量", "Volume"))
                    Slider(value: binding(\.soundVolume), in: 0...1)
                }
            }
            Toggle(L10n.text("登录时启动", "Launch at login"), isOn: Binding(
                get: { model.settings.launchAtLogin },
                set: { value in
                    do { try model.setLaunchAtLogin(value); loginError = "" }
                    catch { loginError = error.localizedDescription }
                }
            ))
            if !loginError.isEmpty { Text(loginError).font(.caption).foregroundStyle(.red) }
            LabeledContent(L10n.text("相伴", "Together"), value: L10n.text("\(model.profile.daysTogether) 天", "\(model.profile.daysTogether) days"))
        }
        .formStyle(.grouped)
    }

    private var chatTab: some View {
        Form {
            Section(L10n.text("DeepSeek API", "DeepSeek API")) {
                SecureField(model.hasAPIKey ? "••••••••••••" : "sk-…", text: $apiKey)
                HStack {
                    Button(L10n.text("保存 Key", "Save Key")) {
                        apiStatus = model.saveAPIKey(apiKey) ? L10n.text("已安全保存到 Keychain。", "Saved securely in Keychain.") : L10n.text("保存失败。", "Could not save the key.")
                        apiKey = ""
                    }
                    Button(L10n.text("测试连接", "Test Connection")) {
                        apiStatus = L10n.text("正在连接…", "Connecting…")
                        Task {
                            do { try await model.deepSeek.testConnection(); apiStatus = L10n.text("连接成功。", "Connection succeeded.") }
                            catch { apiStatus = error.localizedDescription }
                        }
                    }
                    Button(L10n.text("删除 Key", "Delete Key"), role: .destructive) {
                        model.deleteAPIKey(); apiStatus = L10n.text("Key 已删除。", "Key deleted.")
                    }
                }
                if !apiStatus.isEmpty { Text(apiStatus).font(.caption).foregroundStyle(.secondary) }
                Text(L10n.text("只有你主动发送的文字、最近 12 条消息（通常约 6 轮）和手动保存的记忆会发送给 DeepSeek。", "Only messages you send, the latest 12 messages (normally about six rounds), and pinned memories are sent to DeepSeek."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.text("记忆", "Memory")) {
                if model.memories.isEmpty {
                    Text(L10n.text("还没有保存的记忆。", "No pinned memories yet.")).foregroundStyle(.secondary)
                } else {
                    ForEach(model.memories) { memory in
                        HStack {
                            Text(memory.content).lineLimit(2)
                            Spacer()
                            Button(role: .destructive) { model.deleteMemory(memory.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Button(L10n.text("清除对话与记忆", "Clear conversation and memories"), role: .destructive) {
                    model.clearConversationAndMemories()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Image(systemName: "cat.fill").font(.system(size: 58)).foregroundStyle(.yellow)
            Text("Quantux").font(.largeTitle.bold())
            Text(L10n.text("一只聪明、温暖、活泼但不打扰的桌面猫咪。", "A clever, warm desktop cat that stays lively without getting in your way."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("macOS 26+ · Apple Silicon").font(.caption).foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(30)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<PetSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct MenuBarView: View {
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        Text(L10n.text("\(model.settings.nickname) · 相伴 \(model.profile.daysTogether) 天", "\(model.settings.nickname) · \(model.profile.daysTogether) days together"))
            .font(.headline)
        Divider()
        Button(L10n.text("聊天…", "Chat…")) { model.openChatFromMenu() }
            .keyboardShortcut("c")
        Button(L10n.text("给零食", "Give Treat")) { model.giveTreat() }
        Button(model.settings.isDoNotDisturb ? L10n.text("关闭勿扰", "Disable Do Not Disturb") : L10n.text("开启勿扰", "Enable Do Not Disturb")) {
            model.toggleDoNotDisturb()
        }
        Divider()
        SettingsLink { Text(L10n.text("设置…", "Settings…")) }
        Button(L10n.text("退出 Quantux", "Quit Quantux")) { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
