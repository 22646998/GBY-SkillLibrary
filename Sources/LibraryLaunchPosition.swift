import SwiftUI
import AppKit

// SwiftUI may relocate a window to the active display while reopening it.
// Keep a separate local frame and start watching moves only after restoration.
struct LibraryLaunchPosition: NSViewRepresentable {
    nonisolated static let frameKey = "libraryWindow.lastFrame"

    nonisolated static func savedFrame(in defaults: UserDefaults) -> CGRect? {
        guard let value = defaults.string(forKey:frameKey) else {return nil}
        let rect = NSRectFromString(value)
        guard !rect.isEmpty, rect.minX.isFinite, rect.minY.isFinite,
              rect.maxX.isFinite, rect.maxY.isFinite else {return nil}
        return rect
    }

    nonisolated static func frame(for saved: CGRect?, restored: CGRect, in screens: [CGRect], fallback visible: CGRect) -> CGRect {
        guard !visible.isEmpty, !restored.isEmpty else {return restored}
        // A usable window can straddle displays or extend just past a screen edge.
        func reachable(_ frame: CGRect) -> Bool {
            let titleBar = CGRect(x:frame.minX,y:frame.maxY - 28,width:frame.width,height:28)
            return screens.contains { screen in
                let grip = screen.intersection(titleBar)
                return grip.width >= 64 && grip.height >= 14
            }
        }
        if let saved, reachable(saved) {return saved}
        if reachable(restored) {return restored}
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
            guard let window else {return}
            if placed {observeChanges(in:window); return}
            center.addObserver(self, selector:#selector(placeIfVisible),
                               name:NSWindow.didBecomeMainNotification, object:window)
            center.addObserver(self, selector:#selector(placeIfVisible),
                               name:NSWindow.didChangeOcclusionStateNotification, object:window)
            // SwiftUI can attach the view to a window that is already visible.
            DispatchQueue.main.async { [weak self] in self?.placeIfVisible() }
        }

        @objc private func placeIfVisible() {
            guard !placed, let window, window.isVisible, let fallback = window.screen ?? NSScreen.main else {return}
            placed = true
            NotificationCenter.default.removeObserver(self)
            if !window.styleMask.contains(.fullScreen) {
                let target = LibraryLaunchPosition.frame(for:LibraryLaunchPosition.savedFrame(in:.standard),
                    restored:window.frame,in:NSScreen.screens.map(\.visibleFrame),fallback:fallback.visibleFrame)
                if window.frame != target {window.setFrame(target,display:true,animate:false)}
            }
            observeChanges(in:window)
            rememberFrame()
        }

        private func observeChanges(in window: NSWindow) {
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification,
                         NSWindow.didEndLiveResizeNotification, NSWindow.willCloseNotification] {
                NotificationCenter.default.addObserver(self,selector:#selector(rememberFrame),name:name,object:window)
            }
        }

        @objc private func rememberFrame() {
            guard let window, !window.inLiveResize, !window.isMiniaturized,
                  !window.styleMask.contains(.fullScreen), window.screen != nil else {return}
            UserDefaults.standard.set(NSStringFromRect(window.frame),forKey:LibraryLaunchPosition.frameKey)
        }
    }

    func makeNSView(context:Context) -> Anchor { Anchor() }
    func updateNSView(_ view:Anchor,context:Context) {}
}
