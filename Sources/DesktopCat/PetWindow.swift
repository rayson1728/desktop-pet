import AppKit
import SwiftUI

/// Borderless, transparent, floating panel that holds the cat.
final class PetWindow: NSPanel {
    init(model: CatModel, scale: CGFloat) {
        let size = NSSize(width: CatModel.canvasSize.width * scale, height: CatModel.canvasSize.height * scale)
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false

        let host = DragHostView(model: model)
        host.frame = NSRect(origin: .zero, size: size)
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setCatScale(_ scale: CGFloat) {
        let size = NSSize(width: CatModel.canvasSize.width * scale, height: CatModel.canvasSize.height * scale)
        // Keep the bottom-center (where the keyboard sits) anchored.
        let old = frame
        let origin = NSPoint(x: old.midX - size.width / 2, y: old.minY)
        setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

/// Hosts the SwiftUI cat and turns mouse input into either a drag
/// (move the window) or a click (pet the cat).
final class DragHostView: NSView {
    private let model: CatModel
    private let hosting: NSHostingView<CatView>
    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var didDrag = false

    var onMoved: (() -> Void)?

    init(model: CatModel) {
        self.model = model
        hosting = NSHostingView(rootView: CatView(model: model))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        hosting.frame = bounds
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin ?? .zero
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x, dy = now.y - dragStartMouse.y
        if !didDrag && hypot(dx, dy) < 3 { return }
        didDrag = true
        window?.setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            (window?.delegate as? PetWindowDelegate)?.petWindowMoved()
            onMoved?()
        } else if let d = window?.delegate as? PetWindowDelegate {
            d.catClicked()
        } else {
            model.pet()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = (window?.delegate as? PetWindowDelegate)?.contextMenu() {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }
}

protocol PetWindowDelegate: NSWindowDelegate {
    func petWindowMoved()
    func contextMenu() -> NSMenu?
    func catClicked()
}
