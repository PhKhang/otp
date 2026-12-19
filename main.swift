import AppKit
import ServiceManagement
import UniformTypeIdentifiers

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var accounts: [Account] = []
    private var vaultReadable = true
    private var copiedUntil = Date.distantPast
    private var hovering = false
    private var liveItems: [(NSMenuItem, Account)] = []
    private var managing = false
    private var codeRows: [NSMenuItem] = []
    private var normalItems: [NSMenuItem] = []
    private var manageHeader: NSMenuItem?
    private var manageToggle: MenuButton?

    func applicationDidFinishLaunching(_ note: Notification) {
        if let saved = Vault.load() { accounts = saved } else { vaultReadable = false }
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
        render()
        let next = Date(timeIntervalSince1970: ceil(Date().timeIntervalSince1970))
        let timer = Timer(fire: next, interval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tick() {
        if hovering { render() }
        refreshCodes()
    }

    // Explicit names bc plain @objc exports mouseEnteredWith:
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { hovering = true; render(fading: true) }
    @objc(mouseExited:) func mouseExited(with event: NSEvent) { hovering = false; render(fading: true) }

    @objc private func clicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true { showMenu() } else { copyDefault() }
    }

    private func copyDefault() {
        guard let a = accounts.first else { return showMenu() }
        copy(a)
    }

    @objc private func copyCode(_ sender: NSMenuItem) { copy(accounts[sender.tag]) }

    private func copy(_ a: Account) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(a.code(), forType: .string)
        pb.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        copiedUntil = Date().addingTimeInterval(1)
        render(fading: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { [weak self] in self?.render(fading: true) }
    }

    private let iconSize = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)

    private func render(fading: Bool = false) {
        guard let button = item.button else { return }
        if fading {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.2
            button.layer?.add(fade, forKey: "iconFade")
        }
        if Date() < copiedUntil { button.image = symbol("doc.on.clipboard"); return }
        guard hovering, let a = accounts.first else { button.image = symbol("asterisk.circle"); return }
        let left = a.secondsLeft()
        let fraction = Double(left) / Double(a.period)
        let color = countdownColor(left: left, period: a.period, in: button.effectiveAppearance)
        button.image = left <= 50
            ? symbol(String(format: "%02d.circle", left), color: color, ring: fraction)
            : drawnCircle(left, color, ring: fraction)
    }

    private func countdownColor(left: Int, period: Int, in appearance: NSAppearance) -> NSColor {
        let f = 1 - Double(left - 1) / Double(max(period - 1, 1))
        var color = NSColor.labelColor
        appearance.performAsCurrentDrawingAppearance {
            let base = NSColor.labelColor.usingColorSpace(.sRGB) ?? .black
            let orange = NSColor.systemOrange.usingColorSpace(.sRGB) ?? .orange
            color = base.blended(withFraction: f * f, of: orange) ?? base
        }
        return color
    }

    private func symbol(_ name: String, color: NSColor? = nil, ring: Double = 1) -> NSImage? {
        guard let color else {
            let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(iconSize)
            img?.isTemplate = true
            return img
        }
        let config = iconSize
            .applying(.init(paletteColors: [color]))
            .applying(.init(variableValueMode: .draw))
        let img = NSImage(systemSymbolName: name, variableValue: ring, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        img?.isTemplate = false
        return img
    }

    private func drawnCircle(_ n: Int, _ color: NSColor, ring: Double) -> NSImage {
        let size = NSImage(systemSymbolName: "50.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(iconSize)?.size ?? NSSize(width: 19, height: 19)
        return NSImage(size: size, flipped: false) { r in
            let line = min(r.width, r.height) / 13
            let d = min(r.width, r.height) - line - 0.5
            let center = NSPoint(x: r.midX, y: r.midY)
            let track = NSBezierPath(ovalIn: NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d))
            track.lineWidth = line
            color.withAlphaComponent(0.3).setStroke()
            track.stroke()
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: d / 2, startAngle: 90, endAngle: 90 - 360 * ring, clockwise: true)
            arc.lineWidth = line
            color.setStroke()
            arc.stroke()
            let text = NSAttributedString(string: "\(n)", attributes: [
                .font: NSFont.systemFont(ofSize: d * 0.48, weight: .medium), .foregroundColor: color])
            let t = text.size()
            text.draw(at: NSPoint(x: (r.width - t.width) / 2, y: (r.height - t.height) / 2))
            return true
        }
    }

    private func showMenu() {
        item.menu = buildMenu()
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        liveItems = []
        codeRows = []
        managing = false
        let header = note("Manage Codes")
        header.isHidden = true
        menu.addItem(header)
        if !vaultReadable {
            menu.addItem(note("Can't read codes from the Keychain"))
        } else if accounts.isEmpty {
            menu.addItem(note("No codes yet: import a backup file"))
        }
        for (i, a) in accounts.enumerated() {
            let row = command(a.label, #selector(copyCode(_:)), tag: i, checked: i == 0)
            row.toolTip = copyTip(i)
            codeRows.append(row)
            liveItems.append((row, a))
            menu.addItem(row)
        }
        refreshCodes()
        menu.addItem(.separator())
        let toggle = NSMenuItem()
        toggle.view = MenuButton(title: "Manage Codes…") { [weak self] in self?.toggleManaging() }
        toggle.isHidden = accounts.isEmpty
        menu.addItem(toggle)
        let others = [
            command("Import…", #selector(importFile), enabled: vaultReadable),
            command("Export…", #selector(exportFile), enabled: !accounts.isEmpty),
            .separator(),
            command("Start at Login", #selector(toggleLogin), checked: SMAppService.mainApp.status == .enabled),
            command("Quit Asteri", #selector(quit), key: "q"),
        ]
        others.forEach(menu.addItem)
        manageHeader = header
        manageToggle = toggle.view as? MenuButton
        normalItems = others
        return menu
    }

    private func toggleManaging() {
        managing.toggle()
        manageHeader?.isHidden = !managing
        manageToggle?.title = managing ? "Done" : "Manage Codes…"
        normalItems.forEach { $0.isHidden = managing }
        for (i, row) in codeRows.enumerated() {
            row.action = managing ? nil : #selector(copyCode(_:))
            row.submenu = managing ? accountMenu(i) : nil
            row.toolTip = managing ? nil : copyTip(i)
        }
    }

    private func copyTip(_ i: Int) -> String? { i == 0 ? nil : "Click to copy" }

    func menuDidClose(_ menu: NSMenu) { liveItems = [] }

    private func accountMenu(_ i: Int) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        m.addItem(command("Set as Default", #selector(makeDefault(_:)), tag: i, enabled: i != 0))
        m.addItem(command("Rename…", #selector(rename(_:)), tag: i))
        m.addItem(command("Delete…", #selector(delete(_:)), tag: i))
        return m
    }

    private func refreshCodes() {
        guard !liveItems.isEmpty else { return }
        let size = NSFont.menuFont(ofSize: 0).pointSize
        for (row, a) in liveItems {
            var code = a.code()
            code.insert(" ", at: code.index(code.startIndex, offsetBy: code.count / 2))
            let title = NSMutableAttributedString(string: code, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)])
            title.append(NSAttributedString(string: "   " + a.label, attributes: [
                .font: NSFont.menuFont(ofSize: size), .foregroundColor: NSColor.secondaryLabelColor]))
            row.attributedTitle = title
        }
    }

    private func command(_ title: String, _ action: Selector, key: String = "", tag: Int = 0,
                         enabled: Bool = true, checked: Bool = false) -> NSMenuItem {
        let m = NSMenuItem(title: title, action: action, keyEquivalent: key)
        m.target = self
        m.tag = tag
        m.isEnabled = enabled
        m.state = checked ? .on : .off
        return m
    }

    private func note(_ title: String) -> NSMenuItem {
        let m = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        m.isEnabled = false
        return m
    }

    @objc private func makeDefault(_ sender: NSMenuItem) {
        accounts.insert(accounts.remove(at: sender.tag), at: 0)
        persist()
    }

    @objc private func rename(_ sender: NSMenuItem) {
        let i = sender.tag
        let field = NSTextField(string: accounts[i].label)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        let alert = NSAlert()
        alert.messageText = "Rename code"
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newName = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !newName.isEmpty else { return }
        accounts[i].label = newName
        persist()
    }

    @objc private func delete(_ sender: NSMenuItem) {
        let i = sender.tag
        let alert = NSAlert()
        alert.messageText = "Delete “\(accounts[i].label)”?"
        alert.informativeText = "Its secret is removed from the Keychain. This can't be undone unless you have a backup file."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        accounts.remove(at: i)
        persist()
    }

    @objc private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return inform("Couldn't read that file", "It needs to be a UTF-8 text file.")
        }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var added = 0, duplicates = 0, unrecognized = 0
        for line in lines {
            guard let a = Account(uri: line) else { unrecognized += 1; continue }
            if accounts.contains(where: { $0.secret == a.secret && $0.label == a.label }) { duplicates += 1; continue }
            accounts.append(a)
            added += 1
        }
        if added > 0 { persist() }
        inform("Imported \(added) code\(added == 1 ? "" : "s")",
               "\(duplicates) already present, \(unrecognized) line\(unrecognized == 1 ? "" : "s") not recognized as otpauth://totp.")
    }

    @objc private func exportFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "asteri-backup.txt"
        panel.allowedContentTypes = [.plainText]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try (accounts.map(\.uri).joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            inform("Export failed", error.localizedDescription)
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            inform("Couldn't change Start at Login", error.localizedDescription)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func persist() {
        if !Vault.save(accounts) { inform("Couldn't save to the Keychain", "Your last change was not saved.") }
        render()
    }

    private func inform(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate()
        alert.runModal()
    }
}

final class MenuButton: NSView {
    var title: String { didSet { needsDisplay = true } }
    private let onClick: () -> Void

    init(title: String, onClick: @escaping () -> Void) {
        self.title = title
        self.onClick = onClick
        super.init(frame: NSRect(x: 0, y: 0, width: 120, height: 24))
        autoresizingMask = .width
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let lit = enclosingMenuItem?.isHighlighted == true
        if lit {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 5, yRadius: 5).fill()
        }
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.menuFont(ofSize: 0),
            .foregroundColor: lit ? NSColor.selectedMenuItemTextColor : NSColor.labelColor])
        text.draw(at: NSPoint(x: 30, y: (bounds.height - text.size().height) / 2))
    }

    override func mouseUp(with event: NSEvent) { onClick() }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
