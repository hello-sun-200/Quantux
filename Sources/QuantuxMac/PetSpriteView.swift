import AppKit

@MainActor
protocol PetSpriteViewDelegate: AnyObject {
    func petViewDidSingleClick(_ view: PetSpriteView)
    func petViewDidDoubleClick(_ view: PetSpriteView)
    func petView(_ view: PetSpriteView, draggedTo screenPoint: CGPoint)
    func petViewDidEndDragging(_ view: PetSpriteView, at screenPoint: CGPoint)
    func petView(_ view: PetSpriteView, showMenuFor event: NSEvent)
}

@MainActor
final class PetSpriteView: NSView {
    weak var delegate: PetSpriteViewDelegate?
    private(set) var currentFrame: SpriteSheet.Frame?
    private(set) var hitThreshold = 0.08
    private var didDrag = false
    private var pendingSingleClick: DispatchWorkItem?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.contentsGravity = .resizeAspect
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
    }

    required init?(coder: NSCoder) { nil }

    func display(_ frame: SpriteSheet.Frame, hitThreshold: Double) {
        currentFrame = frame
        self.hitThreshold = hitThreshold
        layer?.contents = frame.image
        layer?.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    }

    func isOpaque(atWindowPoint point: CGPoint) -> Bool {
        currentFrame?.isOpaque(at: point, viewSize: bounds.size, threshold: hitThreshold) ?? false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        didDrag = false
        if event.clickCount >= 2 {
            pendingSingleClick?.cancel()
            delegate?.petViewDidDoubleClick(self)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        didDrag = true
        delegate?.petView(self, draggedTo: NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            delegate?.petViewDidEndDragging(self, at: NSEvent.mouseLocation)
            return
        }
        guard event.clickCount == 1 else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.delegate?.petViewDidSingleClick(self)
        }
        pendingSingleClick = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: item)
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.petView(self, showMenuFor: event)
    }
}

@MainActor
final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
