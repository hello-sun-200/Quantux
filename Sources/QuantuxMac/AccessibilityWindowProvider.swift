import AppKit
import ApplicationServices
import Foundation

@MainActor
final class AccessibilityWindowProvider {
    private var lastExternalPID: pid_t?

    var isTrusted: Bool { AXIsProcessTrusted() }

    @discardableResult
    func requestPermission() -> Bool {
        // The SDK exposes this key as a mutable global, which Swift 6 rejects under
        // strict concurrency. Its documented CFString value is stable.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func surfaces(includeWindows: Bool) -> [PlatformSurface] {
        var result = NSScreen.screens.enumerated().map { index, screen in
            PlatformSurface(
                id: "screen-\(index)",
                rect: SurfaceRect(
                    x: screen.visibleFrame.minX,
                    y: screen.visibleFrame.minY,
                    width: screen.visibleFrame.width,
                    height: 0
                ),
                kind: .screenFloor
            )
        }
        guard includeWindows, isTrusted else { return result }

        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID = front.processIdentifier
        }
        guard let pid = lastExternalPID else { return result }
        let app = AXUIElementCreateApplication(pid)
        guard let windows: [AXUIElement] = attribute(app, kAXWindowsAttribute as String) else { return result }

        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? 0
        for (index, window) in windows.enumerated() {
            let minimized: Bool = attribute(window, kAXMinimizedAttribute as String) ?? false
            let role: String = attribute(window, kAXRoleAttribute as String) ?? ""
            guard !minimized, role == (kAXWindowRole as String),
                  let point = pointAttribute(window, kAXPositionAttribute as String),
                  let size = sizeAttribute(window, kAXSizeAttribute as String),
                  size.width >= 160, size.height >= 100 else { continue }
            let appKitY = primaryMaxY - point.y - size.height
            result.append(
                PlatformSurface(
                    id: "window-\(pid)-\(index)",
                    rect: SurfaceRect(x: point.x, y: appKitY, width: size.width, height: size.height),
                    kind: .windowTop
                )
            )
        }
        return result
    }

    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    private func pointAttribute(_ element: AXUIElement, _ name: String) -> CGPoint? {
        guard let value: AXValue = attribute(element, name), AXValueGetType(value) == .cgPoint else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }

    private func sizeAttribute(_ element: AXUIElement, _ name: String) -> CGSize? {
        guard let value: AXValue = attribute(element, name), AXValueGetType(value) == .cgSize else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value, .cgSize, &size) ? size : nil
    }
}
