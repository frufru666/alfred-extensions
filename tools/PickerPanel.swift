// Native picker panel shared by Emoji Picker and GIF Search.
// Alfred's Grid View can't outline the selection, set its own height, or scroll without moving the
// selection, so these workflows open this panel instead. Behaviour:
//   type to search · arrows select · trackpad/mouse wheel only scrolls · click or ↩ chooses
//   ⌘↩ copy only · ⌥↩ alternate action · esc or clicking elsewhere closes
// Layout uses the 8-pt scale; radius 8 for tiles, 16 for the panel (a window, not a card).
import AppKit

struct PickerTile {
    var id: String
    var title: String
    var subtitle: String
    var glyph: String? = nil        // drawn as text (emoji)
    var imageURL: URL? = nil        // loaded async; animated GIFs animate
    var payload: String             // handed back when chosen
}

enum PickerAction { case paste, copy, alt }
struct PickerResult { let tile: PickerTile; let action: PickerAction }

final class PickerOptions {
    var columns = 10
    var visibleRows = 5
    var tileAspect: CGFloat = 1                 // height ÷ width
    var placeholder = "Search"
    var initialQuery = ""
    var hint = "↩ paste · ⌘↩ copy · esc close"
    var debounce: TimeInterval = 0              // > 0 for network sources
    /// Produces tiles for a query. May call back on any thread; stale callbacks are ignored.
    var search: (_ query: String, _ done: @escaping (_ tiles: [PickerTile], _ message: String?) -> Void) -> Void = { _, done in done([], nil) }
}

private enum Metrics {
    static let width: CGFloat = 650             // matches the Alfred theme width
    static let pad: CGFloat = 16
    static let gap: CGFloat = 8
    static let field: CGFloat = 40
    static let footer: CGFloat = 24
    static let tileRadius: CGFloat = 8
    static let panelRadius: CGFloat = 16
}

// MARK: - Views

/// Stretchable rounded-rect mask: only the corners are fixed, the middle resizes with the view.
private func roundedMask(radius: CGFloat) -> NSImage {
    let edge = radius * 2 + 1
    let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        return true
    }
    img.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
    img.resizingMode = .stretch
    return img
}

/// Always overlay scrollers: with a mouse connected macOS switches to classic ones, which take width from the
/// grid, drop it a column and make ↑/↓ land one tile off.
private final class OverlayScrollView: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }
}

/// Takes the keyboard without activating this helper, so the app the user came from stays frontmost for the paste.
private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// The helper has no main menu, so ⌘A/C/V/X/Z never reach the field editor on their own.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let shift = mods == [.command, .shift]
        guard mods == .command || shift, let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        let action: Selector?
        switch key {
        case "a" where !shift: action = #selector(NSText.selectAll(_:))
        case "c" where !shift: action = #selector(NSText.copy(_:))
        case "v" where !shift: action = #selector(NSText.paste(_:))
        case "x" where !shift: action = #selector(NSText.cut(_:))
        case "z": action = shift ? Selector(("redo:")) : Selector(("undo:"))
        default: action = nil
        }
        if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// Emoji drawn into a padded vector image: some glyphs (🫡) overflow their text bounds and would be clipped in a label.
private var emojiImages: [String: NSImage] = [:]
private func emojiImage(_ s: String) -> NSImage {
    if let img = emojiImages[s] { return img }
    let img = NSImage(size: NSSize(width: 100, height: 100), flipped: false) { rect in
        let text = NSAttributedString(string: s, attributes: [.font: NSFont(name: "Apple Color Emoji", size: 76)!])
        let size = text.size()
        text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
        return true
    }
    emojiImages[s] = img
    return img
}

private final class TileView: NSView {
    let image = NSImageView()
    var onClick: ((NSEvent.ModifierFlags) -> Void)?
    var isSelected = false { didSet { needsDisplay = true } }
    private var hovered = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        image.imageScaling = .scaleProportionallyUpOrDown
        image.animates = true
        image.wantsLayer = true
        image.layer?.cornerRadius = Metrics.tileRadius - 3
        image.layer?.masksToBounds = true
        image.translatesAutoresizingMaskIntoConstraints = false
        addSubview(image)
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4), image.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            image.topAnchor.constraint(equalTo: topAnchor, constant: 4), image.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let accent = NSColor.controlAccentColor
        layer?.cornerRadius = Metrics.tileRadius
        layer?.borderWidth = isSelected ? 2 : 0
        layer?.borderColor = accent.cgColor
        layer?.backgroundColor = isSelected ? accent.withAlphaComponent(0.2).cgColor
            : hovered ? NSColor.labelColor.withAlphaComponent(0.07).cgColor : NSColor.clear.cgColor
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { onClick?(event.modifierFlags) }
    func resetHover() { hovered = false }
}

private final class TileItem: NSCollectionViewItem {
    static let id = NSUserInterfaceItemIdentifier("tile")
    override func loadView() { view = TileView() }
    var tileView: TileView { view as! TileView }
}

// MARK: - Controller

private final class Picker: NSObject, NSCollectionViewDataSource, NSTextFieldDelegate, NSWindowDelegate {
    let o: PickerOptions
    var onDone: (PickerResult?) -> Void
    var tiles: [PickerTile] = []
    var selected = 0
    var generation = 0
    var debounceTimer: Timer?
    var images: [URL: NSImage] = [:]
    var loading = Set<URL>()
    /// Set once a choice is made, so hiding the panel (which resigns key) isn't read as a dismissal.
    var finished = false

    let panel: KeyPanel
    let field = NSTextField()
    let collection = NSCollectionView()
    let scroll = OverlayScrollView()
    let footer = NSTextField(labelWithString: "")
    let hint = NSTextField(labelWithString: "")
    let empty = NSTextField(labelWithString: "")
    let tileSize: NSSize

    init(_ o: PickerOptions, onDone: @escaping (PickerResult?) -> Void) {
        self.o = o
        self.onDone = onDone
        let inner = Metrics.width - Metrics.pad * 2
        let w = floor((inner - Metrics.gap * CGFloat(o.columns - 1)) / CGFloat(o.columns))
        tileSize = NSSize(width: w, height: round(w * o.tileAspect))
        let gridH = CGFloat(o.visibleRows) * tileSize.height + CGFloat(o.visibleRows - 1) * Metrics.gap
        let height = Metrics.pad + Metrics.field + Metrics.gap + gridH + Metrics.gap + Metrics.footer + Metrics.pad
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: Metrics.width, height: height),
                         styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        build(gridHeight: gridH, height: height)
    }

    func build(gridHeight: CGFloat, height: CGFloat) {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .modalPanel
        panel.hidesOnDeactivate = false          // the helper is never active
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let bg = NSVisualEffectView(frame: panel.contentRect(forFrameRect: panel.frame))
        bg.material = .popover
        bg.blendingMode = .behindWindow
        bg.state = .active
        // A layer corner radius doesn't clip the behind-window blur or the window shadow; a mask image does both.
        bg.maskImage = roundedMask(radius: Metrics.panelRadius)
        panel.contentView = bg

        let inner = Metrics.width - Metrics.pad * 2
        field.frame = NSRect(x: Metrics.pad, y: height - Metrics.pad - Metrics.field, width: inner, height: Metrics.field)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 22)
        field.placeholderString = o.placeholder
        field.stringValue = o.initialQuery
        field.delegate = self
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        bg.addSubview(field)

        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = tileSize
        layout.minimumInteritemSpacing = Metrics.gap
        layout.minimumLineSpacing = Metrics.gap
        collection.collectionViewLayout = layout
        collection.dataSource = self
        collection.isSelectable = false          // selection is ours: scrolling must never move it
        collection.backgroundColors = [.clear]
        collection.register(TileItem.self, forItemWithIdentifier: TileItem.id)

        scroll.frame = NSRect(x: Metrics.pad, y: Metrics.pad + Metrics.footer + Metrics.gap, width: inner, height: gridHeight)
        scroll.documentView = collection
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        bg.addSubview(scroll)

        empty.frame = NSRect(x: Metrics.pad, y: scroll.frame.midY - 12, width: inner, height: 24)
        empty.alignment = .center
        empty.textColor = .secondaryLabelColor
        empty.font = .systemFont(ofSize: 15)
        bg.addSubview(empty)

        footer.frame = NSRect(x: Metrics.pad, y: Metrics.pad, width: inner * 0.65, height: Metrics.footer)
        footer.lineBreakMode = .byTruncatingTail
        footer.font = .systemFont(ofSize: 13)
        bg.addSubview(footer)
        hint.frame = NSRect(x: Metrics.pad + inner * 0.65, y: Metrics.pad, width: inner * 0.35, height: Metrics.footer)
        hint.alignment = .right
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .tertiaryLabelColor
        hint.stringValue = o.hint
        bg.addSubview(hint)
    }

    /// Resident picker, after closing: clears the query and refreshes the tiles, so the next show has nothing to load.
    func prepare() {
        panel.makeFirstResponder(nil)
        field.stringValue = ""
        runSearch(immediately: true)
    }

    /// `prepared`: the tiles for the current query are already loaded.
    func show(prepared: Bool = false) {
        finished = false
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main!
        let vf = screen.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x: vf.midX - Metrics.width / 2, y: vf.maxY - vf.height * 0.18))
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
        if !prepared { runSearch(immediately: true) }
        // Debug: PICKER_WINDOW_ID=1 prints the window number so `screencapture -l` can grab just the panel.
        if ProcessInfo.processInfo.environment["PICKER_WINDOW_ID"] != nil { FileHandle.standardError.write("window=\(panel.windowNumber)\n".data(using: .utf8)!) }
    }

    // MARK: Search

    func controlTextDidChange(_ obj: Notification) { runSearch(immediately: o.debounce == 0) }

    func runSearch(immediately: Bool) {
        debounceTimer?.invalidate()
        generation += 1
        let gen = generation, query = field.stringValue.trimmingCharacters(in: .whitespaces)
        let go = { [weak self] in
            guard let self else { return }
            if self.o.debounce > 0 { self.empty.stringValue = "Searching…"; self.empty.isHidden = false }
            DispatchQueue.global(qos: .userInitiated).async {
                self.o.search(query) { tiles, message in
                    DispatchQueue.main.async {
                        guard gen == self.generation else { return }     // a newer query is in flight
                        self.apply(tiles, message: message)
                    }
                }
            }
        }
        if immediately { go() } else {
            debounceTimer = Timer.scheduledTimer(withTimeInterval: o.debounce, repeats: false) { _ in go() }
        }
    }

    func apply(_ newTiles: [PickerTile], message: String?) {
        tiles = newTiles
        selected = 0
        collection.reloadData()
        collection.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        empty.stringValue = message ?? (tiles.isEmpty ? "No results" : "")
        empty.isHidden = !tiles.isEmpty && message == nil
        updateFooter()
    }

    // MARK: Data source

    func collectionView(_ cv: NSCollectionView, numberOfItemsInSection section: Int) -> Int { tiles.count }

    func collectionView(_ cv: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = cv.makeItem(withIdentifier: TileItem.id, for: indexPath) as! TileItem
        configure(item.tileView, index: indexPath.item)
        return item
    }

    func configure(_ v: TileView, index: Int) {
        let t = tiles[index]
        v.isSelected = index == selected
        v.resetHover()
        v.setAccessibilityLabel(t.title)
        v.image.layer?.cornerRadius = t.glyph == nil ? Metrics.tileRadius - 3 : 0
        if let g = t.glyph {
            v.image.image = emojiImage(g)
        } else if let url = t.imageURL {
            v.image.image = images[url]
            if images[url] == nil { load(url) }
        } else { v.image.image = nil }
        v.onClick = { [weak self] flags in
            guard let self else { return }
            self.select(index)
            self.choose(flags.contains(.command) ? .copy : flags.contains(.option) ? .alt : .paste)
        }
    }

    func load(_ url: URL) {
        guard !loading.contains(url) else { return }
        loading.insert(url)
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let img = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                self.images[url] = img
                for ip in self.collection.indexPathsForVisibleItems() where ip.item < self.tiles.count && self.tiles[ip.item].imageURL == url {
                    (self.collection.item(at: ip) as? TileItem)?.tileView.image.image = img
                }
            }
        }.resume()
    }

    // MARK: Selection

    func select(_ index: Int) {
        guard !tiles.isEmpty else { return }
        let old = selected
        selected = max(0, min(index, tiles.count - 1))
        for i in [old, selected] {
            (collection.item(at: IndexPath(item: i, section: 0)) as? TileItem)?.tileView.isSelected = i == selected
        }
        reveal(selected)
        updateFooter()
    }

    /// Moves by whole rows, keeping the column. Stays put at the top and bottom edges; a shorter last row selects its last tile.
    func moveRows(_ delta: Int) {
        guard !tiles.isEmpty else { return }
        let row = selected / o.columns, lastRow = (tiles.count - 1) / o.columns
        let target = max(0, min(row + delta, lastRow))
        guard target != row else { return }
        select(target * o.columns + selected % o.columns)
    }

    /// Scrolls just enough to show the selected tile; never moves the selection.
    func reveal(_ index: Int) {
        let frame = collection.frameForItem(at: index)
        let visible = scroll.contentView.bounds
        var y = visible.origin.y
        if frame.minY < visible.minY { y = frame.minY }
        else if frame.maxY > visible.maxY { y = frame.maxY - visible.height }
        guard y != visible.origin.y else { return }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, y)))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    func updateFooter() {
        guard selected < tiles.count else { footer.stringValue = ""; return }
        let t = tiles[selected]
        let s = NSMutableAttributedString(string: t.title, attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 13, weight: .medium)])
        if !t.subtitle.isEmpty {
            s.append(NSAttributedString(string: "  " + t.subtitle, attributes: [.foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: 13)]))
        }
        footer.attributedStringValue = s
    }

    // MARK: Keys

    /// ⌘↩ reaches the field editor as "noop:", which Swift doesn't expose by name.
    let noopSelector = Selector(("noop:"))

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        let flags = NSApp.currentEvent?.modifierFlags ?? []
        switch sel {
        case #selector(NSResponder.moveLeft(_:)): select(selected - 1)
        case #selector(NSResponder.moveRight(_:)): select(selected + 1)
        case #selector(NSResponder.moveUp(_:)): moveRows(-1)
        case #selector(NSResponder.moveDown(_:)): moveRows(1)
        case #selector(NSResponder.pageUp(_:)), #selector(NSResponder.scrollPageUp(_:)): moveRows(-o.visibleRows)
        case #selector(NSResponder.pageDown(_:)), #selector(NSResponder.scrollPageDown(_:)): moveRows(o.visibleRows)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), #selector(NSResponder.insertLineBreak(_:)), noopSelector:
            if sel == noopSelector && NSApp.currentEvent?.keyCode != 36 && NSApp.currentEvent?.keyCode != 76 { return false }
            choose(flags.contains(.command) ? .copy : flags.contains(.option) ? .alt : .paste)
        case #selector(NSResponder.cancelOperation(_:)): finish(nil)
        default: return false
        }
        return true
    }

    func choose(_ action: PickerAction) {
        guard selected < tiles.count else { return }
        finish(PickerResult(tile: tiles[selected], action: action))
    }

    func windowDidResignKey(_ notification: Notification) { finish(nil) }   // clicked elsewhere

    func finish(_ result: PickerResult?) {
        guard !finished else { return }
        finished = true
        panel.orderOut(nil)
        // Keep the run loop going while the keyboard returns to the frontmost app, so Alfred's paste lands there.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        onDone(result)
    }
}

// MARK: - Entry point

private var activePicker: Picker?

/// Shows the panel and never returns: `onDone` gets the choice (nil when dismissed) and must exit.
func runPicker(_ options: PickerOptions, onDone: @escaping (PickerResult?) -> Never) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let picker = Picker(options) { onDone($0) }
    activePicker = picker
    // Not earlier: a window shown while the app is still launching activates it, nonactivating panel or not.
    NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: nil) { _ in picker.show() }
    app.run()
    exit(0)
}

/// Alfred's JSON for a Run Script output, so Filter utilities can route on {var:mode}.
func alfredJSON(arg: String, mode: String) -> Data {
    let obj: [String: Any] = ["alfredworkflow": ["arg": arg, "variables": ["mode": mode]] as [String: Any]]
    return try! JSONSerialization.data(withJSONObject: obj)
}
func alfredOutput(arg: String, mode: String) { FileHandle.standardOutput.write(alfredJSON(arg: arg, mode: mode)) }

// MARK: - Resident picker

/// Starting a process and building the panel takes about 0.1 s, and keys typed meanwhile go to the app behind it.
/// A resident copy of the helper keeps a ready panel instead; each Alfred run only asks it to show.
/// Messages are JSON over CFMessagePort: request {query, stamp, time, reply: port name}, acknowledged with "ok",
/// then the outcome (Alfred's JSON, or empty when dismissed) goes to the reply port.
private struct PickerRequest: Codable { let query, stamp, reply: String; let time: Double }

/// Changes when any of the files is replaced, so an updated workflow never talks to the old copy.
private func fileStamp(_ files: [URL]) -> String {
    files.map { f in
        var s = stat()
        return stat(f.path, &s) == 0 ? "\(s.st_ino).\(s.st_size).\(s.st_mtimespec.tv_sec)" : "missing"
    }.joined(separator: "-")
}

private var portName: String {
    bundleID + ".panel." + String(stableHash(FileManager.default.currentDirectoryPath + dataDir.path), radix: 16)
}

private var clientReply: Data?

/// Asks the resident picker to show and waits for the outcome. Nil when there is none to ask (or it is outdated,
/// in which case it quits): the caller shows the panel itself.
func askResidentPicker(query: String, files: [URL]) -> Data? {
    guard let server = CFMessagePortCreateRemote(nil, portName as CFString) else { return nil }
    let replyName = portName + ".\(getpid())"
    guard let local = CFMessagePortCreateLocal(nil, replyName as CFString, { _, _, data, _ in
        clientReply = data as Data? ?? Data()
        CFRunLoopStop(CFRunLoopGetMain())
        return nil
    }, nil, nil) else { return nil }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMessagePortCreateRunLoopSource(nil, local, 0), .commonModes)
    let request = PickerRequest(query: query, stamp: fileStamp(files), reply: replyName, time: Date().timeIntervalSince1970)
    var ack: Unmanaged<CFData>?
    let status = CFMessagePortSendRequest(server, 0, try! JSONEncoder().encode(request) as CFData, 1, 1, CFRunLoopMode.defaultMode.rawValue, &ack)
    guard status == kCFMessagePortSuccess, let ack = ack?.takeRetainedValue() as Data?, ack == Data("ok".utf8) else { return nil }
    while clientReply == nil {
        guard CFMessagePortIsValid(server) else { return Data() }      // it quit while the panel was open
        CFRunLoopRunInMode(.defaultMode, 1, false)
    }
    return clientReply
}

private var residentHandler: ((PickerRequest) -> Bool)?

/// Runs the resident picker. `output` turns a choice into what the waiting Alfred run prints.
/// Quits when `files` change or disappear, or when another copy is already running.
func servePicker(_ options: PickerOptions, files: [URL], output: @escaping (PickerResult) -> Data) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let stamp = fileStamp(files)
    // Without this App Nap may slow the hidden process down, which would bring the delay back.
    let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Picker panel on standby")
    let picker = Picker(options) { _ in }
    activePicker = picker
    var busy = false

    func open(_ r: PickerRequest) {
        if busy {                                                       // asked again while open: start over
            picker.finish(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { open(r) }
            return
        }
        busy = true
        picker.onDone = { result in
            if let port = CFMessagePortCreateRemote(nil, r.reply as CFString) {
                CFMessagePortSendRequest(port, 0, (result.map(output) ?? Data()) as CFData, 1, 0, nil, nil)
            }
            busy = false
            picker.prepare()
        }
        picker.field.stringValue = r.query
        picker.show(prepared: r.query.isEmpty)
    }
    residentHandler = { r in
        guard r.stamp == stamp else { DispatchQueue.main.async { exit(0) }; return false }
        guard Date().timeIntervalSince1970 - r.time < 1 else { return false }   // its sender has given up
        DispatchQueue.main.async { open(r) }
        return true
    }
    NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: nil) { _ in
        guard let port = CFMessagePortCreateLocal(nil, portName as CFString, { _, _, data, _ in
            guard let data = data as Data?, let r = try? JSONDecoder().decode(PickerRequest.self, from: data) else { return nil }
            return Unmanaged.passRetained(Data((residentHandler?(r) == true ? "ok" : "no").utf8) as CFData)
        }, nil, nil) else { exit(0) }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMessagePortCreateRunLoopSource(nil, port, 0), .commonModes)
        picker.prepare()
    }
    let check = Timer(timeInterval: 600, repeats: true) { _ in if !busy && fileStamp(files) != stamp { exit(0) } }
    check.tolerance = 60
    RunLoop.main.add(check, forMode: .common)
    withExtendedLifetime(activity) { app.run() }
    exit(0)
}
