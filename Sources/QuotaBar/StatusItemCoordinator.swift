import AppKit
import Combine
import QuotaCore

/// AppKit status items share the usage panel and keep their secondary-click menu.
@MainActor
final class StatusItemCoordinator: NSObject {
    private enum Glyph: Equatable {
        case app
        case logo
        case text(Double?)
        case meter(MeterReading, MenuBarStyle, AlertLevel, MeterMode)
    }

    private struct Entry: Equatable {
        var id: ProviderID?
        var name: String
        var glyph: Glyph
        var figure: String? = nil
        var mark: ProviderID? = nil
    }

    @MainActor
    private final class Item {
        let entry: Entry
        var image: NSImage
        var reset: Task<Void, Never>?

        init(entry: Entry, image: NSImage) {
            self.entry = entry
            self.image = image
        }
    }

    private var items: [Item] = []
    private var statusItem: NSStatusItem?
    private let tip = StatusItemTip()
    private weak var store: UsageStore?
    private var subscription: AnyCancellable?

    /// Runs on the main queue after store changes to sync the other surfaces.
    var onStoreChange: (() -> Void)?

    var button: NSStatusBarButton? {
        guard let statusItem, statusItem.isVisible else { return nil }
        return statusItem.button
    }

    func start(store: UsageStore) {
        self.store = store
        // Creating the item inside applicationDidFinishLaunching can leave
        // its window unplaced. Give AppKit a turn, then check it once.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, let store = self.store else { return }
            self.install()
            self.subscription = store.objectWillChange
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.render()
                    self?.onStoreChange?()
                }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self, let item = self.statusItem, item.isVisible,
                      (item.button?.window?.frame.height ?? 0) < 1
                else { return }
                self.tip.detach()
                NSStatusBar.system.removeStatusItem(item)
                self.install()
            }
        }
    }

    private func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            tip.attach(to: button)
        }
        statusItem = item
        for item in items { item.reset?.cancel() }
        items = []
        render()
    }

    private func entries(for store: UsageStore) -> [Entry] {
        let app = Entry(id: nil, name: "QuotaBar", glyph: .app)
        guard store.menuBarIconMode != .hidden else { return [] }
        guard store.showsProviderMenuBarItems, !store.isPrivacyMasked else { return [app] }

        let ids = store.menuBar.visibleProviders(store.menuBarProviders)
        if ids.isEmpty { return [app] }
        return ids.map { id in
            let preferences = store.menuBar[id]
            let name = store.displayName(for: id)
            let mark = preferences.showsLogo ? id : nil
            let mode = preferences.meterMode ?? store.meterMode
            switch preferences.display ?? store.menuBar.defaultDisplay {
            case .logo:
                return Entry(id: id, name: name, glyph: .logo)
            case .text:
                let percent = store.headlinePercent(for: id)
                return Entry(id: id, name: name,
                             glyph: .text(percent.map { mode.shownPercent(fromUsed: $0) }),
                             figure: percent.map { mode.figureText(fromUsed: $0) }, mark: mark)
            case .meter:
                let reading = store.meterReading(for: id)
                let style = preferences.style ?? store.menuBarStyle
                // Keep the grouped items in system ink until a limit is critical.
                let alert = store.alertSettings.level(for: reading.headline ?? 0)
                let level: AlertLevel = alert == .critical ? .critical : .none
                return Entry(id: id, name: name, glyph: .meter(reading, style, level, mode),
                             figure: reading.headline.map { mode.figureText(fromUsed: $0) }, mark: mark)
            }
        }
    }

    /// Keep the enabled providers together so the system places them as one
    /// menu-bar item. Only redraw entries whose readings or settings changed.
    private func render() {
        guard let store, let statusItem, let button = statusItem.button else { return }
        let entries = entries(for: store)
        let visible = !entries.isEmpty
        if statusItem.isVisible != visible { statusItem.isVisible = visible }
        guard entries != items.map(\.entry) else { return }
        var previous = Dictionary(uniqueKeysWithValues: items.map { ($0.entry.id, $0) })
        items = entries.map { entry in
            if let item = previous.removeValue(forKey: entry.id) {
                if item.entry == entry { return item }
                item.reset?.cancel()
            }
            return Item(entry: entry, image: image(for: entry))
        }
        for item in previous.values { item.reset?.cancel() }
        tip.hide()
        tip.name = entries.count == 1 ? entries[0].name : "QuotaBar"
        tip.rows = tipRows(for: entries, store: store)
        button.setAccessibilityLabel(entries.map(\.name).joined(separator: ", "))
        let figures = entries.compactMap { entry in entry.figure.map { "\(entry.name): \($0)" } }
        let summary = entries.count == 1 ? entries[0].figure : (figures.isEmpty ? nil : figures.joined(separator: ", "))
        button.setAccessibilityValue(summary)
        drawItems(on: button)
    }

    /// What the hint over the icon lists: every limit of every provider the
    /// item stands for — Codex's session beside its week — with what is left
    /// of each, whatever the icon itself shows.
    private func tipRows(for entries: [Entry], store: UsageStore) -> [StatusItemTip.Row] {
        entries.flatMap { entry -> [StatusItemTip.Row] in
            guard let id = entry.id,
                  let windows = store.displayPhase(for: id)?.snapshot?.ownWindows, !windows.isEmpty
            else { return [] }
            let limits = windows.map { window in
                StatusItemTip.Row(title: window.menuName,
                                  figure: MeterMode.remaining.figureText(fromUsed: window.usedPercent ?? 0))
            }
            return [StatusItemTip.Row(title: entry.name, figure: nil, isHeader: true)] + limits
        }
    }

    private func drawItems(on button: NSStatusBarButton) {
        let images = items.map { item in
            item.entry.mark == nil ? item.image : MenuBarIcon.withProviderBackground(item.image)
        }
        button.image = MenuBarIcon.group(images, for: button)
    }

    private func image(for entry: Entry) -> NSImage {
        switch entry.glyph {
        case .app: return MenuBarIcon.appMark()
        case .logo: return entry.id.map(MenuBarIcon.providerMark) ?? MenuBarIcon.appMark()
        case let .text(value): return MenuBarIcon.providerFigure(value, mark: entry.mark)
        case let .meter(reading, style, level, mode):
            return MenuBarIcon.providerMeter(mark: entry.mark, reading: reading, style: style, level: level, mode: mode)
        }
    }

    /// Refill the meter of the provider that reset. A settings or privacy
    /// change cancels the animation before the new entry is drawn.
    func playReset(for id: ProviderID, from before: MeterReading) {
        guard !Motion.reduced else { return }
        render()
        guard let button, let item = items.first(where: { $0.entry.id == id }), item.reset == nil,
              case let .meter(target, style, level, mode) = item.entry.glyph
        else { return }
        let mark = item.entry.mark
        item.reset = Task { @MainActor [weak self, weak item, weak button] in
            let frames = 54
            let start = ProcessInfo.processInfo.systemUptime
            for frame in 0...frames {
                guard !Task.isCancelled, let self, let item, let button else { return }
                let t = Double(frame) / Double(frames)
                let eased = 1 - pow(1 - t, 3)
                item.image = MenuBarIcon.providerMeter(
                    mark: mark, reading: Self.blend(before, target, eased), style: style, level: level, mode: mode)
                self.drawItems(on: button)
                let due = start + 0.9 * Double(frame + 1) / Double(frames)
                let wait = due - ProcessInfo.processInfo.systemUptime
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            }
            guard !Task.isCancelled, let self, let item, let button else { return }
            self.shine(on: button, for: item)
            item.reset = nil
        }
    }

    /// The beat after the refill: the button's background brightens and
    /// fades, and a band of light crosses the glyph, masked to its pixels so
    /// only the ink shines.
    private func shine(on button: NSStatusBarButton, for item: Item) {
        let image = item.image
        guard let group = button.image, let index = items.firstIndex(where: { $0 === item }),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return }
        button.wantsLayer = true
        guard let host = button.layer else { return }
        let bounds = host.bounds
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let ink = dark ? NSColor.white : NSColor.black

        let glow = CALayer()
        let precedingWidth = items.prefix(index).reduce(CGFloat.zero) { $0 + $1.image.size.width + MenuBarIcon.providerSpacing }
        let itemX = (bounds.width - group.size.width) / 2 + precedingWidth
        glow.frame = CGRect(x: itemX, y: 2, width: image.size.width, height: bounds.height - 4)
        glow.cornerRadius = 5
        glow.backgroundColor = ink.withAlphaComponent(0.16).cgColor
        glow.opacity = 0
        host.addSublayer(glow)
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [0, 1, 0]
        pulse.keyTimes = [0, 0.3, 1]
        pulse.duration = 0.6
        glow.add(pulse, forKey: "pulse")

        let size = image.size
        let imageFrame = CGRect(
            x: itemX, y: (bounds.height - size.height) / 2,
            width: size.width, height: size.height)
        let band = CAGradientLayer()
        band.frame = imageFrame
        band.startPoint = CGPoint(x: 0, y: 0.5)
        band.endPoint = CGPoint(x: 1, y: 0.5)
        let light = (dark ? NSColor.white : NSColor(white: 0.55, alpha: 1)).cgColor
        band.colors = [NSColor.clear.cgColor, light, NSColor.clear.cgColor]
        band.locations = [-0.6, -0.3, 0]
        let mask = CALayer()
        mask.frame = band.bounds
        mask.contents = cgImage
        mask.contentsGravity = .resizeAspect
        band.mask = mask
        host.addSublayer(band)
        let run = CABasicAnimation(keyPath: "locations")
        run.fromValue = [-0.6, -0.3, 0]
        run.toValue = [1, 1.3, 1.6]
        run.duration = 0.62
        run.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        band.locations = [1, 1.3, 1.6]
        band.add(run, forKey: "run")

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            glow.removeFromSuperlayer()
            band.removeFromSuperlayer()
        }
    }

    private static func blend(_ from: MeterReading, _ to: MeterReading, _ t: Double) -> MeterReading {
        func mix(_ a: Double?, _ b: Double?) -> Double? {
            guard let b else { return nil }
            guard let a else { return b }
            return min(100, max(0, a + (b - a) * t))
        }
        var reading = MeterReading(short: mix(from.short, to.short), long: mix(from.long, to.long))
        if to.preferred != nil { reading.preferred = mix(from.preferred ?? from.headline, to.preferred) }
        return reading
    }

    @objc private func clicked() {
        tip.hide()
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if secondary {
            MenuPanelController.shared.close()
            showMenu()
        } else {
            MenuPanelController.shared.toggle(from: button)
        }
    }

    private func showMenu() {
        guard let store, let statusItem else { return }
        menuActions = []
        let menu = NSMenu()
        add(menu, L10n.t("Menu Bar Settings…", "菜单栏设置…"), "") { SettingsWindow.open(section: .menuBar) }
        if !store.isPrivacyMasked {
            for item in items where item.entry.glyph != .logo {
                if let id = item.entry.id, let limits = limitMenu(for: id, store: store) {
                    menu.addItem(limits)
                }
            }
        }
        menu.addItem(.separator())

        add(menu, L10n.t("Refresh Now", "立即刷新"), "r") { [store] in store.refreshAll() }
        menu.addItem(updateItem(store: store))
        menu.addItem(runItem(store: store))
        add(menu, L10n.t("Feedback…", "反馈…"), "") { SettingsWindow.open(section: .feedback) }
        add(menu, L10n.t("Settings…", "设置…"), ",") { SettingsWindow.open() }
        menu.addItem(.separator())
        add(menu, L10n.t("About QuotaBar", "关于 QuotaBar"), "") { SettingsWindow.open(section: .about) }
        add(menu, L10n.t("Quit QuotaBar", "退出 QuotaBar"), "q") { NSApp.terminate(nil) }

        // Attached for this click only: a menu left on the item would also
        // take over the primary click.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// The same per-provider limit choice as double-clicking its card.
    private func limitMenu(for id: ProviderID, store: UsageStore) -> NSMenuItem? {
        guard let windows = store.displayPhase(for: id)?.snapshot?.windows.filter({ $0.usedPercent != nil }), windows.count > 1
        else { return nil }
        let name = store.displayName(for: id)
        let mode = store.menuBar[id].meterMode ?? store.meterMode
        let item = NSMenuItem(title: L10n.t("\(name) Limit Shown", "\(name) 显示的额度"), action: nil, keyEquivalent: "")
        let menu = NSMenu()
        let picked = store.pickedHeadlineWindow(for: id)
        let following = windows.contains { $0.id == picked } ? picked : nil
        let automatic = add(menu, L10n.t("Automatic (fullest of the plan's)", "自动（套餐里用得最满的）"),
                            detail: store.displayPhase(for: id)?.snapshot?.headlineWindow?.menuName)
        { [store] in store.setHeadlineWindow(nil, for: id) }
        automatic.state = following == nil ? .on : .off
        menu.addItem(.separator())
        for window in windows {
            let used = window.usedPercent ?? 0
            let row = add(menu, window.menuName, detail: QuotaFormat.percent(mode.shownPercent(fromUsed: used)))
            { [store] in store.setHeadlineWindow(window.id, for: id) }
            row.state = following == window.id ? .on : .off
        }
        item.submenu = menu
        return item
    }

    /// Says where an update has got to; every state opens the update card,
    /// which shows what changed and installs it, or says it is up to date.
    private func updateItem(store: UsageStore) -> NSMenuItem {
        let item: NSMenuItem
        switch store.updateStage {
        case .checking:
            item = NSMenuItem(title: L10n.t("Checking for Updates…", "正在检查更新…"), action: nil, keyEquivalent: "")
        case let .downloading(release):
            item = NSMenuItem(title: L10n.t("Downloading \(release.version)…", "正在下载 \(release.version)…"), action: nil, keyEquivalent: "")
        case let .readyToInstall(release), let .available(release):
            item = makeClosureItem(L10n.t("Update to \(release.version)…", "更新到 \(release.version)…"), "") { [store] in
                UpdateWindow.show(store: store)
            }
        case .failed:
            item = makeClosureItem(L10n.t("Update Failed…", "更新失败…"), "") { [store] in
                UpdateWindow.show(store: store)
            }
        case .idle:
            item = makeClosureItem(L10n.t("Check for Updates…", "检查更新…"), "") { [store] in
                store.checkForUpdate(manual: true, presenting: true)
            }
        }
        return item
    }

    /// Quota Run from the menu bar: signing in when this Mac isn't, otherwise
    /// who it is signed in as. Both open Settings → Quota Run, the first
    /// scrolled down to the sign-in card.
    private func runItem(store: UsageStore) -> NSMenuItem {
        if let account = store.run.account {
            return makeClosureItem("Quota Run · @\(account.username)…", "") {
                SettingsWindow.open(section: .run)
            }
        }
        return makeClosureItem(L10n.t("Sign In to Quota Run…", "登录 Quota Run…"), "") {
            SettingsWindow.open(section: .run, anchor: RunSignInCard.anchor)
        }
    }

    private var menuActions: [ClosureTarget] = []

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ key: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let item = makeClosureItem(title, key, action)
        menu.addItem(item)
        return item
    }

    /// A row with a secondary figure set against the menu's right edge.
    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, detail: String?, _ action: @escaping () -> Void) -> NSMenuItem {
        let item = add(menu, title, "", action)
        if let detail {
            let style = NSMutableParagraphStyle()
            style.tabStops = [NSTextTab(textAlignment: .right, location: 230)]
            let text = NSMutableAttributedString(
                string: title,
                attributes: [.font: NSFont.menuFont(ofSize: 0), .paragraphStyle: style])
            text.append(NSAttributedString(
                string: "\t" + detail,
                attributes: [.font: NSFont.menuFont(ofSize: 0), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style]))
            item.attributedTitle = text
        }
        return item
    }

    private func makeClosureItem(_ title: String, _ key: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let target = ClosureTarget(action)
        menuActions.append(target)
        let item = NSMenuItem(title: title, action: #selector(ClosureTarget.fire), keyEquivalent: key)
        item.target = target
        return item
    }
}


/// The hint over the menu-bar icon, drawn by QuotaBar. The system's tooltip is
/// dismissed by a mouse-exit that never arrives when the item resizes under
/// the pointer (its width follows the figures) or the pointer crosses to
/// another display, and then it stays on the desktop. This one is shown
/// after a short hover and hidden by whichever comes first: the pointer
/// being anywhere but over the icon — checked on a timer, not on an event —
/// a click, a change of displays, or eight seconds.
@MainActor
final class StatusItemTip: NSObject {
    /// One line of the hint: a provider's name, or one of its limits with
    /// what is left of it.
    struct Row {
        var title: String
        var figure: String?
        var isHeader = false
    }

    var name = "QuotaBar"
    /// Every limit of every provider, grouped under its name; the click hint
    /// when there is no reading to show.
    var rows: [Row] = []
    private weak var button: NSStatusBarButton?
    private var trackingArea: NSTrackingArea?
    private var panel: NSPanel?
    private var showTask: Task<Void, Never>?
    private var watch: Timer?
    private var shownAt = Date.distantPast

    private static let delay: Duration = .milliseconds(800)
    private static let lifetime: TimeInterval = 8

    func attach(to button: NSStatusBarButton) {
        self.button = button
        let trackingArea = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        self.trackingArea = trackingArea
        button.addTrackingArea(trackingArea)
        NotificationCenter.default.addObserver(
            self, selector: #selector(hideNotification), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func detach() {
        hide()
        if let trackingArea { button?.removeTrackingArea(trackingArea) }
        trackingArea = nil
        button = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func hideNotification() { hide() }

    // Named outright: on a plain NSObject, Swift would export these as
    // `mouseEnteredWith:` / `mouseExitedWith:`, and the tracking area's
    // `mouseEntered:` then raised an unrecognized-selector exception at
    // every hover, and the hint never showed.
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) {
        showTask?.cancel()
        showTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            self?.show()
        }
    }

    @objc(mouseExited:) func mouseExited(with event: NSEvent) { hide() }

    func hide() {
        showTask?.cancel()
        showTask = nil
        watch?.invalidate()
        watch = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private var pointerOverIcon: Bool {
        guard let frame = button?.window?.frame else { return false }
        return frame.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
    }

    private func show() {
        guard panel == nil, pointerOverIcon, let window = button?.window, !MenuPanelController.shared.isOpen else { return }
        let (lines, size) = rows.isEmpty ? hintLines() : usageLines()

        let content = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        content.material = .toolTip
        content.state = .active
        content.wantsLayer = true
        content.layer?.cornerRadius = 6
        content.addSubview(lines)

        let screen = window.screen ?? NSScreen.main
        var origin = NSPoint(x: window.frame.midX - size.width / 2, y: window.frame.minY - size.height - 4)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
            origin.y = max(origin.y, visible.minY + 4)
        }
        let panel = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.contentView = content
        panel.orderFrontRegardless()
        self.panel = panel
        shownAt = Date()
        watch = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !self.pointerOverIcon || Date().timeIntervalSince(self.shownAt) > Self.lifetime { self.hide() }
            }
        }
    }

    private func hintLines() -> (view: NSView, size: NSSize) {
        let label = NSTextField(labelWithString: L10n.t(
            "\(name) — click for usage, right-click for the menu", "\(name) — 点击查看用量，右键打开菜单"))
        label.font = .systemFont(ofSize: 12)
        label.textColor = .labelColor
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 16, height: label.frame.height + 8)
        label.frame.origin = NSPoint(x: 8, y: 4)
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.addSubview(label)
        return (view, size)
    }

    /// The rows as two columns: names down the left, what is left down the
    /// right, every figure ending on the same edge.
    private func usageLines() -> (view: NSView, size: NSSize) {
        let font = NSFont.systemFont(ofSize: 12)
        let headerFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let inset = NSSize(width: 10, height: 7)
        let indent: CGFloat = 10
        let columnGap: CGFloat = 20
        let rowSpacing: CGFloat = 2
        let groupSpacing: CGFloat = 7

        func field(_ text: String, _ font: NSFont, _ color: NSColor) -> NSTextField {
            let field = NSTextField(labelWithString: text)
            field.font = font
            field.textColor = color
            field.sizeToFit()
            return field
        }

        let names = rows.map { row in
            field(row.title, row.isHeader ? headerFont : font, row.isHeader ? .labelColor : .secondaryLabelColor)
        }
        let figures = rows.map { row in row.figure.map { field($0, font, .labelColor) } }
        let rowHeight = names.map(\.frame.height).max() ?? 0
        let nameWidth = zip(rows, names).map { row, name in
            (row.isHeader ? 0 : indent) + name.frame.width
        }.max() ?? 0
        let figureWidth = figures.compactMap { $0?.frame.width }.max() ?? 0
        var height = inset.height * 2
        for (index, row) in rows.enumerated() {
            if index > 0 { height += row.isHeader ? groupSpacing : rowSpacing }
            height += rowHeight
        }
        let size = NSSize(
            width: inset.width * 2 + nameWidth + (figureWidth > 0 ? columnGap + figureWidth : 0),
            height: height)

        let view = NSView(frame: NSRect(origin: .zero, size: size))
        var top = inset.height
        for (index, row) in rows.enumerated() {
            if index > 0 { top += row.isHeader ? groupSpacing : rowSpacing }
            let y = size.height - top - rowHeight
            let name = names[index]
            name.frame.origin = NSPoint(x: inset.width + (row.isHeader ? 0 : indent), y: y)
            view.addSubview(name)
            if let figure = figures[index] {
                figure.frame.origin = NSPoint(x: size.width - inset.width - figure.frame.width, y: y)
                view.addSubview(figure)
            }
            top += rowHeight
        }
        return (view, size)
    }
}
