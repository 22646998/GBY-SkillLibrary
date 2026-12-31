import SwiftUI
import AppKit

// Keep an already usable frame. A window restored to another display needs a
// new origin, and a smaller size only when it cannot fit the primary screen.
struct LibraryLaunchPosition: NSViewRepresentable {
    nonisolated static func frame(for restored: CGRect, in visible: CGRect) -> CGRect {
        guard !visible.isEmpty, !restored.isEmpty, !visible.contains(restored) else {return restored}
        let width = min(restored.width,visible.width)
        let height = min(restored.height,visible.height)
        return CGRect(x:floor(visible.midX - width/2), y:floor(visible.midY - height/2),
                      width:width, height:height)
    }

    final class Anchor: NSView {
        private var placed = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard !placed, let window else {return}
            center.addObserver(self, selector:#selector(placeIfVisible),
                               name:NSWindow.didBecomeMainNotification, object:window)
            center.addObserver(self, selector:#selector(placeIfVisible),
                               name:NSWindow.didChangeOcclusionStateNotification, object:window)
            // SwiftUI can attach the view to a window that is already visible.
            DispatchQueue.main.async { [weak self] in self?.placeIfVisible() }
        }

        @objc private func placeIfVisible() {
            // NSScreen.main follows keyboard focus. The first screen is the
            // user's designated primary display, even with focus elsewhere.
            guard !placed, let window, window.isVisible, let primary = NSScreen.screens.first else {return}
            placed = true
            NotificationCenter.default.removeObserver(self)
            guard !window.styleMask.contains(.fullScreen) else {return}
            let target = LibraryLaunchPosition.frame(for:window.frame,in:primary.visibleFrame)
            if window.frame != target {window.setFrame(target,display:true,animate:false)}
        }
    }

    func makeNSView(context:Context) -> Anchor { Anchor() }
    func updateNSView(_ view:Anchor,context:Context) {}
}
