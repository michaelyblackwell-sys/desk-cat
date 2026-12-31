// Desk Cat as an app of its own: a see-through window over everything, with the cat's page in it.
// The page decides what the cat does. This file gives it a window, menus, the pointer, and two things to look at: where windows are and where desktop icons are.
import AppKit
import WebKit

/// The cats, in one file in his Library. The copy from the last time the app was opened stays beside it.
final class Store {
    let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Desk Cat", isDirectory: true)
    var file: URL { folder.appendingPathComponent("cats.json") }
    var kept: [String: String] = [:]
    var changed = false
    var waiting = false
    var safe = true

    func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        if let found = try? JSONDecoder().decode([String: String].self, from: data) {
            kept = found
            try? data.write(to: folder.appendingPathComponent("cats-before.json"), options: .atomic)
        } else {                                                          // never write over a file that can't be read
            let aside = folder.appendingPathComponent("cats-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            safe = (try? FileManager.default.moveItem(at: file, to: aside)) != nil
        }
    }

    func save() {
        guard changed, safe else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(kept).write(to: file, options: .atomic)
            changed = false
        } catch { NSLog("Desk Cat couldn't save: \(error)") }
    }
}

final class CatWindow: NSWindow {
    override var canBecomeKey: Bool { true }                              // so the panel can be typed in
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class CatView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {     // no Reload or Back on a cat
        menu.items.filter { ["WKMenuItemIdentifierReload", "WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierGoForward"].contains($0.identifier?.rawValue ?? "") }.forEach { menu.removeItem($0) }
    }
}

/// Asks Finder for the size of desktop icons and where the middle of each one is. No names.
let whereIconsAre = """
tell application "Finder"
set s to 64
try
set s to icon size of icon view options of window of desktop
end try
set o to s as text
repeat with p in (get desktop position of every item of desktop)
try
set o to o & ";" & ((item 1 of p) as integer) & "," & ((item 2 of p) as integer)
end try
end repeat
return o
end tell
"""

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    let store = Store()
    var window: CatWindow!
    var web: CatView!
    var face: NSStatusItem?
    var catMenu = NSMenu(title: "Cat")
    var before: NSRunningApplication?
    var watching: Int?
    var watch: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.load()
        NSApp.mainMenu = mainMenu()
        let start = NSRect(x: 0, y: 0, width: 460, height: 600)
        let setup = WKWebViewConfiguration()
        setup.preferences.inactiveSchedulingPolicy = .none                // the cat keeps walking while he works in other apps
        setup.userContentController.add(self, name: "cat")
        web = CatView(frame: start, configuration: setup)
        web.navigationDelegate = self
        if web.responds(to: Selector(("_setDrawsBackground:"))) { web.setValue(false, forKey: "drawsBackground") }
        web.underPageBackgroundColor = .clear
        window = CatWindow(contentRect: start, styleMask: [.borderless], backing: .buffered, defer: false)
        window.title = "Desk Cat"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.isMovable = false
        window.canHide = false                                            // Hide Others in another app leaves the cat where it is
        window.animationBehavior = .none
        window.contentView = web
        window.orderFrontRegardless()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        loadPage()
    }

    func loadPage() {
        guard let page = Bundle.main.resourceURL?.appendingPathComponent("page.html") else { return }
        stopWatching()
        let scripts = web.configuration.userContentController
        scripts.removeAllUserScripts()
        scripts.addUserScript(WKUserScript(source: "window.DeskData = \(text(store.kept));", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web.loadFileURL(page, allowingReadAccessTo: page)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadPage() }

    @objc func screensChanged() { run("window.DeskCatApp && DeskCatApp.go && DeskCatApp.go()") }

    // a click on the Dock icon, or opening the app again
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        run("window.DeskApp && DeskApp.open()")
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { store.save() }

    // MARK: what the page asks for

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let said = message.body as? [String: Any], let what = said["op"] as? String else { return }
        let id = said["id"] as? Int ?? 0
        switch what {
        case "bounds":
            answer(id, box(window.frame))
        case "move":
            move(said)
            answer(id, box(window.frame))
        case "screens":
            answer(id, NSScreen.screens.map { ["workArea": box($0.visibleFrame)] })
        case "pointer":
            let spot = NSEvent.mouseLocation
            answer(id, ["x": Double(spot.x), "y": Double(top - spot.y)])
        case "through":
            window.ignoresMouseEvents = said["on"] as? Bool ?? true
        case "show":
            if !NSApp.isActive { before = NSWorkspace.shared.frontmostApplication }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(web)
        case "back":
            guard NSApp.isActive, let other = before, !other.isTerminated else { return }
            before = nil
            NSApp.yieldActivation(to: other)
            _ = other.activate(from: NSRunningApplication.current, options: [])
        case "save":
            guard let key = said["key"] as? String, let value = said["text"] as? String else { return }
            store.kept[key] = value
            store.changed = true
            if !store.waiting {
                store.waiting = true
                perform(#selector(saveSoon), with: nil, afterDelay: 0.5)
            }
        case "copy":
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(said["text"] as? String ?? "", forType: .string)
            answer(id, true)
        case "menu":
            fill(catMenu, said["items"] as? [[String: Any]] ?? [])
        case "tray":
            setFace(said)
            answer(id, true)
        case "look":
            if said["what"] as? String == "windows" { watchWindows(id) } else { findIcons(id) }
        case "stop":
            if watching == id { stopWatching() }
        default:
            break
        }
    }

    @objc func saveSoon() {
        store.waiting = false
        store.save()
    }

    // MARK: places. The page counts down from the top of the main screen, macOS counts up from the bottom of it.

    var top: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    func box(_ frame: NSRect) -> [String: Double] {
        ["x": Double(frame.minX), "y": Double(top - frame.maxY), "width": Double(frame.width), "height": Double(frame.height)]
    }

    func move(_ said: [String: Any]) {
        guard let x = said["x"] as? Double, let y = said["y"] as? Double, let wide = said["width"] as? Double, let high = said["height"] as? Double, wide > 0, high > 0 else { return }
        let frame = NSRect(x: CGFloat(x), y: top - CGFloat(y) - CGFloat(high), width: CGFloat(wide), height: CGFloat(high))
        if frame.size == window.frame.size { window.setFrameOrigin(frame.origin) } else { window.setFrame(frame, display: true) }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    // MARK: looking around, only while "Find folders and windows by itself" is on

    func watchWindows(_ id: Int) {
        stopWatching()
        watching = id
        watch = Timer.scheduledTimer(timeInterval: 2, target: self, selector: #selector(seeWindows), userInfo: nil, repeats: true)
        seeWindows()
    }

    func stopWatching() {
        watch?.invalidate()
        watch = nil
        watching = nil
    }

    /// Front to back: a number and a place for each window. Never a title.
    @objc func seeWindows() {
        guard let id = watching else { return }
        let skip = ["WindowManager", "Window Server", "Dock", "Control Center", "Notification Center", "loginwindow"]
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var list: [[Double]] = []
        for one in all {
            guard (one[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  ((one[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) > 0.1,
                  !skip.contains(one[kCGWindowOwnerName as String] as? String ?? ""),
                  let number = one[kCGWindowNumber as String] as? NSNumber,
                  let place = one[kCGWindowBounds as String] as? [String: Any] else { continue }
            list.append([number.doubleValue] + ["X", "Y", "Width", "Height"].map { (place[$0] as? NSNumber)?.doubleValue ?? 0 })
        }
        tell(id, "out", text(list) + "\n")
    }

    /// Finder answers in its own time, and the first time macOS asks him if that's allowed, so this waits off to the side.
    func findIcons(_ id: Int) {
        let question = whereIconsAre
        DispatchQueue.global(qos: .utility).async {
            let finder = Process()
            let out = Pipe()
            let wrong = Pipe()
            finder.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            finder.arguments = ["-e", question]
            finder.standardOutput = out
            finder.standardError = wrong
            var said = ""
            var trouble = ""
            var code = 1
            do {
                try finder.run()
                said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                trouble = String(decoding: wrong.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                finder.waitUntilExit()
                code = Int(finder.terminationStatus)
            } catch { trouble = "\(error)" }
            let result = (said, trouble, code)
            DispatchQueue.main.async {
                self.tell(id, "out", result.0)
                self.tell(id, "err", result.1)
                self.tell(id, "exit", result.2)
            }
        }
    }

    // MARK: menus

    func fill(_ menu: NSMenu, _ items: [[String: Any]]) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        for item in items {
            if item["type"] as? String == "separator" { menu.addItem(NSMenuItem.separator()); continue }
            guard let label = item["label"] as? String else { continue }
            let row = NSMenuItem(title: label, action: nil, keyEquivalent: "")
            if let inside = item["submenu"] as? [[String: Any]] {
                let more = NSMenu(title: label)
                fill(more, inside)
                row.submenu = more
            } else if let id = item["id"] as? Int {
                row.target = self
                row.action = #selector(pick(_:))
                row.tag = id
            }
            row.state = item["checked"] as? Bool == true ? .on : .off
            menu.addItem(row)
        }
    }

    @objc func pick(_ sender: NSMenuItem) { run("DeskApp.pick(\(sender.tag))") }

    /// The small cat face in the menu bar.
    func setFace(_ said: [String: Any]) {
        let item = face ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if face == nil, let comma = (said["icon"] as? String)?.split(separator: ",").last, let data = Data(base64Encoded: String(comma)), let picture = NSImage(data: data) {
            picture.size = NSSize(width: 18, height: 18)
            picture.isTemplate = true
            item.button?.image = picture
            item.button?.toolTip = said["tip"] as? String
            item.button?.setAccessibilityLabel("Desk Cat")
        }
        face = item
        let menu = NSMenu(title: "Desk Cat")
        fill(menu, said["items"] as? [[String: Any]] ?? [])
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Desk Cat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        item.menu = menu
    }

    func mainMenu() -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ menu: NSMenu) {
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            holder.submenu = menu
            bar.addItem(holder)
        }
        func made(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title)
            items.forEach { menu.addItem($0) }
            return menu
        }
        func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem { NSMenuItem(title: title, action: action, keyEquivalent: key) }
        let others = item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h")
        others.keyEquivalentModifierMask = [.command, .option]
        add("Desk Cat", made("Desk Cat", [item("About Desk Cat", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), NSMenuItem.separator(), others, item("Show All", #selector(NSApplication.unhideAllApplications(_:)), ""), NSMenuItem.separator(), item("Quit Desk Cat", #selector(NSApplication.terminate(_:)), "q")]))
        add("Cat", catMenu)
        add("Edit", made("Edit", [item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "Z"), NSMenuItem.separator(), item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"), item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a")]))
        return bar
    }

    // MARK: talking to the page

    func run(_ script: String) { web.evaluateJavaScript(script, completionHandler: nil) }

    func answer(_ id: Int, _ value: Any) { run("DeskApp.answer(\(id), true, \(text([value]))[0])") }

    func tell(_ id: Int, _ what: String, _ value: Any) { run("DeskApp.said(\(id), '\(what)', \(text([value]))[0])") }

    /// A list or a set of names as JavaScript reads it.
    func text(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value), let written = String(data: data, encoding: .utf8) else { return "null" }
        return written
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
