import AppKit

final class App: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let duration = 50
    private var timer: Timer?
    private var start: TimeInterval = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        setSymbol("asterisk.circle")
        guard let button = item.button else { return }
        button.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil))
    }

    // Explicit names: plain @objc exports mouseEnteredWith:, which AppKit never calls.
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) {
        timer?.invalidate()
        start = ProcessInfo.processInfo.systemUptime
        setSymbol("50.circle")
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc(mouseExited:) func mouseExited(with event: NSEvent) {
        timer?.invalidate()
        timer = nil
        setSymbol("asterisk.circle")
    }

    private func tick() {
        let elapsed = Int((ProcessInfo.processInfo.systemUptime - start).rounded())
        let remaining = max(0, duration - elapsed)
        setSymbol(String(format: "%02d.circle", remaining))
        if remaining == 0 { timer?.invalidate(); timer = nil }
    }

    private func setSymbol(_ name: String) {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image?.isTemplate = true
        item.button?.image = image
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
