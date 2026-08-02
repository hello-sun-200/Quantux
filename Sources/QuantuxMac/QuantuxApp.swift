import AppKit
import SwiftUI

@main
struct QuantuxApp: App {
    @NSApplicationDelegateAdaptor(QuantuxAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Quantux", systemImage: "pawprint.fill") {
            MenuBarView()
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
        }
    }
}

@MainActor
final class QuantuxAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppModel.shared.start()
        if ProcessInfo.processInfo.environment["QUANTUX_SMOKE_TEST"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                FileHandle.standardOutput.write(Data("QUANTUX_SMOKE_OK\n".utf8))
                NSApp.terminate(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.shutdown()
    }
}
