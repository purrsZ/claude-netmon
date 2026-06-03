import Cocoa

// 极简网络监测:支持「桌面悬浮」与「菜单栏」两种模式,可随时切换并记住选择。
final class AppDelegate: NSObject, NSApplicationDelegate {
    let W: CGFloat = 212, H: CGFloat = 54
    var panel: NSPanel!
    var dot: NSView!
    var nodeLabel: NSTextField!
    var delayLabel: NSTextField!
    var subLabel: NSTextField!

    var statusItem: NSStatusItem!
    var miNode: NSMenuItem!
    var miStatus: NSMenuItem!
    var miConns: NSMenuItem!

    var mode = "floating"   // floating | menubar
    var task: Process?
    var buffer = Data()

    func applicationDidFinishLaunching(_ note: Notification) {
        buildPanel()
        buildStatusItem()
        mode = UserDefaults.standard.string(forKey: "mode") ?? "floating"
        applyMode()
        startFeed()
    }

    // MARK: 桌面悬浮窗
    func buildPanel() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.maxX - W - 22, y: screen.maxY - H - 22)
        panel = NSPanel(contentRect: NSRect(x: origin.x, y: origin.y, width: W, height: H),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        let card = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(calibratedWhite: 0.13, alpha: 0.9).cgColor
        card.layer?.cornerRadius = 13
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(calibratedWhite: 1, alpha: 0.14).cgColor
        card.layer?.masksToBounds = true
        panel.contentView = card

        let menu = NSMenu()
        menu.addItem(withTitle: "切换到菜单栏", action: #selector(toggleMode), keyEquivalent: "")
        menu.addItem(withTitle: "重置到右上角", action: #selector(resetPos), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q")
        for it in menu.items { it.target = self }
        card.menu = menu

        dot = NSView(frame: NSRect(x: 15, y: H - 21, width: 7, height: 7))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.layer?.backgroundColor = NSColor.systemGray.cgColor
        card.addSubview(dot)

        nodeLabel = makeLabel(NSRect(x: 28, y: 28, width: 104, height: 18),
                              size: 12, weight: .medium, color: white(0.85), mono: false, align: .left)
        card.addSubview(nodeLabel)
        delayLabel = makeLabel(NSRect(x: W - 72, y: 28, width: 58, height: 18),
                               size: 12.5, weight: .semibold, color: white(0.85), mono: true, align: .right)
        card.addSubview(delayLabel)
        subLabel = makeLabel(NSRect(x: 15, y: 9, width: W - 30, height: 14),
                             size: 10, weight: .regular, color: white(0.42), mono: true, align: .left)
        subLabel.stringValue = "启动中…"
        card.addSubview(subLabel)
    }

    // MARK: 菜单栏
    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let m = NSMenu()
        m.autoenablesItems = false   // 关闭自动置灰,信息行保持正常文字色
        miNode = NSMenuItem(title: "节点: —", action: nil, keyEquivalent: "")
        miStatus = NSMenuItem(title: "状态: —", action: nil, keyEquivalent: "")
        miConns = NSMenuItem(title: "连接: —", action: nil, keyEquivalent: "")
        m.addItem(miNode); m.addItem(miStatus); m.addItem(miConns)
        m.addItem(NSMenuItem.separator())
        let t = NSMenuItem(title: "切换到桌面悬浮", action: #selector(toggleMode), keyEquivalent: ""); t.target = self
        m.addItem(t)
        let q = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"); q.target = self
        m.addItem(q)
        statusItem.menu = m
        if let b = statusItem.button {
            b.imagePosition = .imageOnly
            b.title = ""
            b.image = menuBarImage("…", color: .black, template: true)
        }
    }

    func applyMode() {
        if mode == "menubar" {
            panel.orderOut(nil)
            statusItem.isVisible = true
        } else {
            statusItem.isVisible = false
            panel.orderFrontRegardless()
        }
    }

    @objc func toggleMode() {
        mode = (mode == "menubar") ? "floating" : "menubar"
        UserDefaults.standard.set(mode, forKey: "mode")
        applyMode()
    }

    func white(_ a: CGFloat) -> NSColor { NSColor.white.withAlphaComponent(a) }

    func colors(_ level: String) -> (NSColor, NSColor) {
        switch level {
        case "ok":   return (NSColor.systemGreen.withAlphaComponent(0.9), white(0.85))
        case "warn": return (.systemOrange, .systemOrange)
        case "idle": return (white(0.35), white(0.55))
        default:     return (.systemRed, .systemRed)
        }
    }

    // 把波形图标+文字画成一张图:template=true → 系统当模板图自适应(深栏白/浅栏黑);
    // false → 用指定颜色(橙/红)。彻底解决菜单栏文字不跟随深浅色的问题。
    func menuBarImage(_ text: String, color: NSColor, template: Bool) -> NSImage {
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let ts = (text as NSString).size(withAttributes: attrs)
        let iconW: CGFloat = 18, gap: CGFloat = 4, h: CGFloat = 20
        let w = ceil(iconW + gap + ts.width) + 2
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        let base = NSImage.SymbolConfiguration(pointSize: 15.5, weight: .semibold)
        let name = "waveform.path.ecg"
        let sym: NSImage?
        if template {
            sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(base)
            sym?.isTemplate = true
        } else {
            sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(base.applying(NSImage.SymbolConfiguration(paletteColors: [color])))
            sym?.isTemplate = false
        }
        sym?.draw(in: NSRect(x: 0, y: (h - 16) / 2, width: 18, height: 16))
        (text as NSString).draw(at: NSPoint(x: iconW + gap, y: (h - ts.height) / 2), withAttributes: attrs)
        img.unlockFocus()
        img.isTemplate = template
        return img
    }

    func makeLabel(_ frame: NSRect, size: CGFloat, weight: NSFont.Weight, color: NSColor,
                   mono: Bool, align: NSTextAlignment) -> NSTextField {
        let l = NSTextField(frame: frame)
        l.isEditable = false; l.isBordered = false; l.isSelectable = false; l.drawsBackground = false
        l.font = mono ? .monospacedDigitSystemFont(ofSize: size, weight: weight)
                      : .systemFont(ofSize: size, weight: weight)
        l.textColor = color; l.alignment = align; l.lineBreakMode = .byTruncatingTail
        return l
    }

    func startFeed() {
        var feedPath = Bundle.main.path(forResource: "feed", ofType: "py")
        if feedPath == nil {
            let here = (CommandLine.arguments[0] as NSString).deletingLastPathComponent
            feedPath = here + "/feed.py"
        }
        guard let path = feedPath else { return }
        let t = Process()
        t.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        t.arguments = [path, "3"]
        let pipe = Pipe()
        t.standardOutput = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] fh in
            let data = fh.availableData
            guard !data.isEmpty, let self = self else { return }
            self.buffer.append(data)
            while let nl = self.buffer.firstIndex(of: 0x0A) {
                let line = self.buffer.subdata(in: self.buffer.startIndex..<nl)
                self.buffer.removeSubrange(self.buffer.startIndex...nl)
                if let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] {
                    DispatchQueue.main.async { self.render(obj) }
                }
            }
        }
        try? t.run()
        task = t
    }

    func render(_ o: [String: Any]) {
        let node = o["node"] as? String ?? "?"
        let level = o["level"] as? String ?? "bad"
        let status = o["status"] as? String ?? "?"
        let conns = o["conns"] as? Int ?? 0
        let dl = o["dl"] as? Int ?? 0
        let ul = o["ul"] as? Int ?? 0
        let delayText = o["delayText"] as? String ?? "—"
        let (dotColor, accent) = colors(level)
        let rate = "↓\(hr(dl)) ↑\(hr(ul))"

        // 悬浮窗
        dot.layer?.backgroundColor = dotColor.cgColor
        delayLabel.textColor = accent
        nodeLabel.stringValue = node
        delayLabel.stringValue = delayText
        subLabel.stringValue = "\(conns) 连接   \(rate)   \(status)"

        // 菜单栏:整体画成图。健康→模板图(自适应白/黑);异常→橙/红彩色图
        if let b = statusItem.button {
            b.contentTintColor = nil
            b.title = ""
            switch level {
            case "warn": b.image = menuBarImage(delayText, color: .systemOrange, template: false)
            case "bad":  b.image = menuBarImage(delayText, color: .systemRed, template: false)
            default:     b.image = menuBarImage(delayText, color: .black, template: true)
            }
        }
        miNode.title = "节点: \(node)"
        miStatus.title = "状态: \(status) · \(delayText)"
        miConns.title = "连接 \(conns) · \(rate)"
    }

    func hr(_ n: Int) -> String {
        var v = Double(n)
        for u in ["B", "K", "M", "G"] {
            if v < 1024 { return String(format: v < 10 && u != "B" ? "%.1f%@" : "%.0f%@", v, u) }
            v /= 1024
        }
        return String(format: "%.1fT", v)
    }

    @objc func resetPos() {
        guard let s = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: s.maxX - W - 22, y: s.maxY - H - 22))
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ note: Notification) { task?.terminate() }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
