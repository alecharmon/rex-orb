import Cocoa
import SwiftUI
import CoreGraphics
import Carbon.HIToolbox
import ServiceManagement

// MARK: - Config

enum OrbPlacement: String, Codable, CaseIterable {
    case sidebarTop = "sidebar-top"
    case titlebarGap = "titlebar-gap"
    case topEdgeCap = "top-edge-cap"

    var displayName: String {
        switch self {
        case .sidebarTop:  return "Sidebar Top"
        case .titlebarGap: return "Titlebar Gap"
        case .topEdgeCap:  return "Top Edge Cap"
        }
    }
}

struct OrbConfig: Codable {
    var host: String = "local"              // "local" or any `rex hosts` label
    var session: String = ""                // session label or full session:... ID (empty = first session)
    var hotkey: String = "hyper+1"          // e.g. "hyper+1", "cmd+shift+1", or "" to disable
    var placement: OrbPlacement = .sidebarTop
    var sidebarWidth: CGFloat = 238
    var titlebarOffset: CGFloat = 34
    var orbSize: CGFloat = 42
    var bottomSpacing: CGFloat = 6          // configurable extra spacing under the orb/label (pt)
    var backgroundColor: String = "#171923" // hex color matching Rex sidebar theme
    var alwaysOnTop: Bool = false
    var launchAtLogin: Bool = false

    var effectiveSlotHeight: CGFloat {
        // Base height covers orb + label + top padding, plus user's bottomSpacing
        max(64, orbSize + 30 + max(0, bottomSpacing))
    }

    static let configURL: URL = {
        let dir = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".config/rex", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("orb.json")
    }()

    static func load() -> OrbConfig {
        if let data = try? Data(contentsOf: configURL),
           let cfg = try? JSONDecoder().decode(OrbConfig.self, from: data) {
            return cfg
        }
        // Migrate legacy firstmate-orb.json if present
        let legacyURL = configURL.deletingLastPathComponent().appendingPathComponent("firstmate-orb.json")
        if let data = try? Data(contentsOf: legacyURL),
           let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var cfg = OrbConfig()
            if let h = raw["host"] as? String { cfg.host = h }
            if let s = raw["session"] as? String { cfg.session = s }
            if let w = raw["sidebarWidth"] as? CGFloat { cfg.sidebarWidth = w }
            if let t = raw["titlebarOffset"] as? CGFloat { cfg.titlebarOffset = t }
            cfg.save()
            return cfg
        }
        let def = OrbConfig()
        def.save()
        return def
    }

    func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) {
            try? data.write(to: Self.configURL)
        }
    }
}

extension Color {
    init(hex: String, fallback: Color = Color(red: 0.090, green: 0.098, blue: 0.137)) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let val = UInt64(s, radix: 16) else {
            self = fallback
            return
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        self = Color(red: r, green: g, blue: b)
    }
}

// MARK: - Hotkey Parser & Global Registration

struct ParsedHotkey {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let cocoaModifiers: NSEvent.ModifierFlags
    let keyEquivalent: String

    static func parse(_ spec: String) -> ParsedHotkey? {
        let parts = spec.lowercased()
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty, parts.first != "none", parts.first != "off" else { return nil }

        var carbon: UInt32 = 0
        var cocoa: NSEvent.ModifierFlags = []
        var keyToken: String?

        for p in parts {
            switch p {
            case "hyper":
                carbon |= UInt32(cmdKey | optionKey | controlKey | shiftKey)
                cocoa.formUnion([.command, .option, .control, .shift])
            case "cmd", "command", "super", "meta":
                carbon |= UInt32(cmdKey)
                cocoa.insert(.command)
            case "opt", "option", "alt":
                carbon |= UInt32(optionKey)
                cocoa.insert(.option)
            case "ctrl", "control":
                carbon |= UInt32(controlKey)
                cocoa.insert(.control)
            case "shift":
                carbon |= UInt32(shiftKey)
                cocoa.insert(.shift)
            default:
                keyToken = p
            }
        }

        guard let key = keyToken, let code = keyCodeMap[key] else { return nil }
        return ParsedHotkey(keyCode: code, carbonModifiers: carbon, cocoaModifiers: cocoa, keyEquivalent: key.count == 1 ? key : "")
    }

    private static let keyCodeMap: [String: UInt32] = [
        "a": UInt32(kVK_ANSI_A), "b": UInt32(kVK_ANSI_B), "c": UInt32(kVK_ANSI_C),
        "d": UInt32(kVK_ANSI_D), "e": UInt32(kVK_ANSI_E), "f": UInt32(kVK_ANSI_F),
        "g": UInt32(kVK_ANSI_G), "h": UInt32(kVK_ANSI_H), "i": UInt32(kVK_ANSI_I),
        "j": UInt32(kVK_ANSI_J), "k": UInt32(kVK_ANSI_K), "l": UInt32(kVK_ANSI_L),
        "m": UInt32(kVK_ANSI_M), "n": UInt32(kVK_ANSI_N), "o": UInt32(kVK_ANSI_O),
        "p": UInt32(kVK_ANSI_P), "q": UInt32(kVK_ANSI_Q), "r": UInt32(kVK_ANSI_R),
        "s": UInt32(kVK_ANSI_S), "t": UInt32(kVK_ANSI_T), "u": UInt32(kVK_ANSI_U),
        "v": UInt32(kVK_ANSI_V), "w": UInt32(kVK_ANSI_W), "x": UInt32(kVK_ANSI_X),
        "y": UInt32(kVK_ANSI_Y), "z": UInt32(kVK_ANSI_Z),
        "0": UInt32(kVK_ANSI_0), "1": UInt32(kVK_ANSI_1), "2": UInt32(kVK_ANSI_2),
        "3": UInt32(kVK_ANSI_3), "4": UInt32(kVK_ANSI_4), "5": UInt32(kVK_ANSI_5),
        "6": UInt32(kVK_ANSI_6), "7": UInt32(kVK_ANSI_7), "8": UInt32(kVK_ANSI_8),
        "9": UInt32(kVK_ANSI_9),
        "space": UInt32(kVK_Space), "tab": UInt32(kVK_Tab),
        "f1": UInt32(kVK_F1), "f2": UInt32(kVK_F2), "f3": UInt32(kVK_F3),
        "f4": UInt32(kVK_F4), "f5": UInt32(kVK_F5), "f6": UInt32(kVK_F6),
        "f7": UInt32(kVK_F7), "f8": UInt32(kVK_F8), "f9": UInt32(kVK_F9),
        "f10": UInt32(kVK_F10), "f11": UInt32(kVK_F11), "f12": UInt32(kVK_F12)
    ]
}

final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let callback: () -> Void

    init(hotkey: ParsedHotkey, callback: @escaping () -> Void) {
        self.callback = callback
        register(keyCode: hotkey.keyCode, modifiers: hotkey.carbonModifiers)
    }

    deinit { unregister() }

    private func register(keyCode: UInt32, modifiers: UInt32) {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let hk = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                hk.callback()
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &handlerRef
        )
        let hotKeyID = EventHotKeyID(signature: OSType(0x524F5242), id: 1) // 'RORB'
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    func unregister() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        if let ref = handlerRef { RemoveEventHandler(ref); handlerRef = nil }
    }
}

// MARK: - Models

enum SessionStatus: String {
    case connecting = "connecting"
    case idle = "ready"
    case working = "working"
    case blocked = "needs input"
    case done = "done"
    case error = "offline"

    var ringColor: Color {
        switch self {
        case .working:    return Color(red: 0.30, green: 0.76, blue: 0.99)
        case .blocked:    return Color(red: 0.96, green: 0.62, blue: 0.04)
        case .done:       return Color(red: 0.36, green: 0.66, blue: 1.00)
        case .idle:       return Color(red: 0.38, green: 0.43, blue: 0.54)
        case .error:      return Color(red: 0.97, green: 0.44, blue: 0.44)
        case .connecting: return Color(red: 0.45, green: 0.50, blue: 0.60)
        }
    }
}

struct SessionChoice: Identifiable, Hashable {
    let host: String
    let sessionId: String
    let label: String
    var id: String { "\(host)::\(sessionId)" }
}

// MARK: - Rex Native Icon Loader

struct RexIconStyle {
    let image: NSImage?
    let topColor: Color
    let bottomColor: Color
    let glyphColor: Color
}

final class RexIconCatalog {
    static let shared = RexIconCatalog()
    private let bundle: Bundle?
    private var cache: [String: NSImage] = [:]

    private init() {
        self.bundle = Bundle(path: "/Applications/Rex.app/Contents/Resources/SuperBlockIcons_SuperBlockIcons.bundle")
    }

    func style(forAppName rawName: String?) -> RexIconStyle {
        let key = normalizedGlyphKey(rawName)
        let img = loadImage(key: key)
        switch key {
        case "claude":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.90, green: 0.49, blue: 0.34),
                bottomColor: Color(red: 0.80, green: 0.39, blue: 0.25),
                glyphColor: .white
            )
        case "pi":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.93, green: 0.92, blue: 0.89),
                bottomColor: Color(red: 0.86, green: 0.85, blue: 0.81),
                glyphColor: Color(red: 0.08, green: 0.09, blue: 0.12)
            )
        case "python":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.34, green: 0.60, blue: 0.82),
                bottomColor: Color(red: 0.24, green: 0.48, blue: 0.70),
                glyphColor: .white
            )
        case "codex":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.16, green: 0.19, blue: 0.25),
                bottomColor: Color(red: 0.10, green: 0.12, blue: 0.17),
                glyphColor: .white
            )
        case "gemini":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.30, green: 0.56, blue: 0.97),
                bottomColor: Color(red: 0.20, green: 0.44, blue: 0.88),
                glyphColor: .white
            )
        case "node":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.28, green: 0.58, blue: 0.27),
                bottomColor: Color(red: 0.20, green: 0.46, blue: 0.20),
                glyphColor: .white
            )
        case "bun":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.98, green: 0.94, blue: 0.87),
                bottomColor: Color(red: 0.92, green: 0.86, blue: 0.76),
                glyphColor: Color(red: 0.10, green: 0.11, blue: 0.14)
            )
        case "rust":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.84, green: 0.30, blue: 0.20),
                bottomColor: Color(red: 0.70, green: 0.22, blue: 0.14),
                glyphColor: .white
            )
        case "go":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.05, green: 0.71, blue: 0.86),
                bottomColor: Color(red: 0.00, green: 0.58, blue: 0.74),
                glyphColor: .white
            )
        case "docker":
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.18, green: 0.62, blue: 0.95),
                bottomColor: Color(red: 0.11, green: 0.49, blue: 0.82),
                glyphColor: .white
            )
        default:
            return RexIconStyle(
                image: img,
                topColor: Color(red: 0.20, green: 0.23, blue: 0.31),
                bottomColor: Color(red: 0.13, green: 0.15, blue: 0.21),
                glyphColor: Color(red: 0.92, green: 0.94, blue: 0.98)
            )
        }
    }

    private func loadImage(key: String) -> NSImage? {
        if let cached = cache[key] { return cached }
        if let img = bundle?.image(forResource: "block-glyph-\(key)") {
            cache[key] = img
            return img
        }
        return bundle?.image(forResource: "block-glyph-terminal")
    }

    private func normalizedGlyphKey(_ raw: String?) -> String {
        guard let raw else { return "terminal" }
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let last = name.split(separator: "/").last { name = String(last) }
        if name.hasPrefix("-") { name.removeFirst() }

        let aliases: [String: String] = [
            "claude-code": "claude",
            "claudecode": "claude",
            "python3": "python",
            "nvim": "neovim",
            "vi": "vim",
            "sh": "bash",
            "nodejs": "node",
            "cargo": "rust",
            "rustc": "rust",
            "kubectl": "kube",
            "docker-compose": "docker",
            "psql": "postgres",
            "sqlite3": "sqlite",
            "pi-coding-agent": "pi",
            "opencode-cli": "opencode",
            "gemini-cli": "gemini",
            "codex-cli": "codex",
            "grokbot": "grok"
        ]
        if let mapped = aliases[name] { return mapped }

        for prefix in ["claude", "python", "node", "bun", "codex", "gemini", "opencode", "neovim", "vim", "zsh", "bash", "fish", "git", "docker", "rust", "swift", "go", "ruby", "php"] {
            if name.hasPrefix(prefix) { return prefix }
        }
        return name.isEmpty ? "terminal" : name
    }
}

// MARK: - Persistent Rex Bridge

final class RexBridge: ObservableObject {
    @Published var config: OrbConfig
    @Published var status: SessionStatus = .connecting
    @Published var statusDetail: String = "connecting…"
    @Published var hasUnread: Bool = false
    @Published var sessionLabel: String = ""
    @Published var appName: String = "terminal"
    @Published var isJumping: Bool = false

    @Published var localSessions: [SessionChoice] = []
    @Published var remoteHosts: [String] = []
    @Published var remoteSessionsByHost: [String: [SessionChoice]] = [:]

    private var rexPath: String
    private var bridgeProcess: Process?
    private var stopRequested = false
    private let fifoPath = "/tmp/rex-orb-\(ProcessInfo.processInfo.processIdentifier).cmd"
    private var fifoWriteFD: Int32 = -1

    init(config: OrbConfig) {
        self.config = config
        self.sessionLabel = config.session.isEmpty ? "rex" : config.session
        let candidates = [
            NSHomeDirectory() + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
            "/opt/homebrew/bin/rex",
            "/usr/local/bin/rex"
        ]
        self.rexPath = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) ?? "rex"
    }

    func updateConfig(_ newConfig: OrbConfig, reconnect: Bool = true) {
        let hostOrSessionChanged = (newConfig.host != config.host || newConfig.session != config.session)
        DispatchQueue.main.async {
            self.config = newConfig
            if hostOrSessionChanged {
                self.sessionLabel = newConfig.session.isEmpty ? "rex" : newConfig.session
                self.status = .connecting
                self.statusDetail = "connecting…"
                self.hasUnread = false
            }
        }
        if reconnect && hostOrSessionChanged {
            restart()
        }
    }

    func start() {
        stopRequested = false
        setupFIFO()
        startLuaBridge()
        refreshCatalog()
    }

    func stop() {
        stopRequested = true
        bridgeProcess?.terminate()
        bridgeProcess = nil
        if fifoWriteFD >= 0 {
            close(fifoWriteFD)
            fifoWriteFD = -1
        }
        unlink(fifoPath)
    }

    func restart() {
        bridgeProcess?.terminate()
        bridgeProcess = nil
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.startLuaBridge()
        }
    }

    private func setupFIFO() {
        unlink(fifoPath)
        mkfifo(fifoPath, 0o600)
        fifoWriteFD = open(fifoPath, O_RDWR | O_NONBLOCK)
    }

    func jumpToSession() {
        DispatchQueue.main.async {
            self.hasUnread = false
            if self.status == .done { self.status = .idle; self.statusDetail = "ready" }
            self.isJumping = true
            if let rexApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.superlogical.rex").first {
                rexApp.activate()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
            self?.isJumping = false
        }

        if fifoWriteFD >= 0 {
            let cmd = "select\n"
            _ = cmd.withCString { ptr in
                write(fifoWriteFD, ptr, strlen(ptr))
            }
        }
    }

    /// `rex ls --json` prints `{"sessions": [...]}`; older servers printed a bare array.
    static func parseSessionList(_ data: Data) -> [[String: Any]] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        if let arr = obj as? [[String: Any]] { return arr }
        if let dict = obj as? [String: Any], let arr = dict["sessions"] as? [[String: Any]] { return arr }
        return []
    }

    /// `rex hosts --json` prints `{"home": {...}, "hosts": [{"host": {"label": ...}}]}`.
    static func parseHostLabels(_ data: Data) -> [String] {
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hosts = dict["hosts"] as? [[String: Any]] else { return [] }
        return hosts.compactMap { entry in
            if let host = entry["host"] as? [String: Any] { return host["label"] as? String }
            return entry["label"] as? String
        }
    }

    static func sessionChoices(_ rows: [[String: Any]], host: String) -> [SessionChoice] {
        rows.compactMap { row in
            guard let sid = row["session_id"] as? String else { return nil }
            let label = (row["label"] as? String) ?? sid
            if host.lowercased() == "local", label == "orb-spacer" { return nil }
            return SessionChoice(host: host, sessionId: sid, label: label)
        }
    }

    func refreshCatalog() {
        runRex(["ls", "--json"], timeout: 5) { [weak self] code, out in
            guard let self, code == 0, let data = out.data(using: .utf8) else { return }
            let items = Self.sessionChoices(Self.parseSessionList(data), host: "local")
            DispatchQueue.main.async { self.localSessions = items }
        }

        runRex(["hosts", "--json"], timeout: 5) { [weak self] code, out in
            guard let self, code == 0, let data = out.data(using: .utf8) else { return }
            let labels = Self.parseHostLabels(data)
            DispatchQueue.main.async { self.remoteHosts = labels }
        }
    }

    /// Blocking refresh used when a menu is about to open, so it never shows a stale
    /// or empty list. `rex ls --json` answers in a few tens of milliseconds locally.
    func refreshCatalogSync(localTimeout: TimeInterval = 1.5) {
        guard let data = runRexSync(["ls", "--json"], timeout: localTimeout) else { return }
        localSessions = Self.sessionChoices(Self.parseSessionList(data), host: "local")
    }

    func fetchSessionsForHost(_ hostLabel: String, completion: (() -> Void)? = nil) {
        runRex(["-S", hostLabel, "--timeout", "8s", "ls", "--json"], timeout: 10) { [weak self] code, out in
            guard let self else { return }
            if code == 0, let data = out.data(using: .utf8) {
                let items = Self.sessionChoices(Self.parseSessionList(data), host: hostLabel)
                DispatchQueue.main.async {
                    self.remoteSessionsByHost[hostLabel] = items
                    completion?()
                }
            } else {
                DispatchQueue.main.async { completion?() }
            }
        }
    }

    private func runRexSync(_ args: [String], timeout: TimeInterval) -> Data? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: rexPath)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do { try proc.run() } catch { return nil }

        let deadline = Date().addingTimeInterval(timeout)
        while proc.isRunning && Date() < deadline {
            usleep(20_000)
        }
        if proc.isRunning { proc.terminate() }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return proc.terminationStatus == 0 ? data : nil
    }

    private func runRex(_ args: [String], timeout: TimeInterval = 8, completion: @escaping (Int32, String) -> Void) {
        DispatchQueue.global(qos: .utility).async { [rexPath] in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: rexPath)
            proc.arguments = args
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            do { try proc.run() } catch { completion(-1, ""); return }

            let timer = DispatchSource.makeTimerSource(queue: .global())
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler { if proc.isRunning { proc.terminate() } }
            timer.resume()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            timer.cancel()
            completion(proc.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        }
    }

    private func startLuaBridge() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self, !self.stopRequested else { return }

            let targetSession = self.config.session.replacingOccurrences(of: "\"", with: "\\\"")
            let hostName = self.config.host.replacingOccurrences(of: "\"", with: "\\\"")
            let fifo = self.fifoPath.replacingOccurrences(of: "\"", with: "\\\"")

            let luaScript = """
            local target = "\(targetSession)"
            local host_name = "\(hostName)"
            local fifo = "\(fifo)"
            local resolved_session_id = nil
            local resolved_label = target
            local cached_client_id = nil

            local function emit(obj)
              io.stdout:write(rex.json.encode(obj) .. "\\n")
              io.stdout:flush()
            end

            local function list_and_resolve()
              local res, err = rex.call("session.list", {})
              if not res or not res.sessions then return nil end
              local out = {}
              local found_id = nil
              for _, s in ipairs(res.sessions) do
                table.insert(out, { session_id = s.session_id, label = s.label or s.session_id })
                if target == "" and s.label ~= "orb-spacer" and not found_id then
                  found_id = s.session_id
                  resolved_label = s.label or s.session_id
                elseif s.session_id == target or s.label == target then
                  found_id = s.session_id
                  resolved_label = s.label or target
                end
              end
              emit({ kind = "sessions", host = host_name, sessions = out })
              return found_id
            end

            local function find_app_client()
              local res, err = rex.call("client.list", {})
              if not res or not res.clients then return nil end
              for _, c in ipairs(res.clients) do
                if c.info and c.info.kind == "app" then
                  return c.client_id
                end
              end
              return nil
            end

            local function inspect_session_icon_and_status(sid)
              rex.call("session.attach", { session_id = sid })
              local v = rex.call("session.view", { session_id = sid })
              if not v or not v.windows or not v.windows[1] then return end
              local win = v.windows[1]
              for _, w in ipairs(v.windows) do
                if w.window_id == v.active_window_id then win = w; break end
              end
              local bid = win.focused_block_id
              if not bid then return end

              local app = nil
              local st = rex.call("block.method", { session_id = sid, block_id = bid, method = "program_status" })
              if st and st.records and st.records[1] then
                local rec = st.records[#st.records]
                app = rec.effective_app or rec.app
                emit({ kind = "status", app = app, state = rec.state or rec.status or "", message = rec.message or "" })
              end

              local p = rex.call("block.method", { session_id = sid, block_id = bid, method = "process" })
              if p then
                local fg = p.foreground or p.child
                local proc_app = app or (fg and (fg.argv0 or fg.name))
                if proc_app then
                  emit({ kind = "app", app = proc_app })
                end
              end
            end

            local function select_target()
              local sid = resolved_session_id or list_and_resolve()
              if not sid then
                emit({ kind = "error", detail = "session not found" })
                return
              end
              resolved_session_id = sid
              local cid = cached_client_id or find_app_client()
              if not cid then
                emit({ kind = "error", detail = "no Rex app client" })
                return
              end
              cached_client_id = cid
              local ok, err = rex.call("client.perform", {
                client_id = cid,
                action = "session.select",
                args = { session_id = sid }
              })
              if not ok then
                cached_client_id = find_app_client()
                if cached_client_id then
                  ok, err = rex.call("client.perform", {
                    client_id = cached_client_id,
                    action = "session.select",
                    args = { session_id = sid }
                  })
                end
              end
              if ok then
                emit({ kind = "selected", session_id = sid })
              else
                emit({ kind = "error", detail = tostring(err) })
              end
            end

            resolved_session_id = list_and_resolve()
            cached_client_id = find_app_client()
            if resolved_session_id then
              emit({ kind = "connected", session_id = resolved_session_id, label = resolved_label })
              inspect_session_icon_and_status(resolved_session_id)
            else
              emit({ kind = "error", detail = "session not found" })
            end

            local unread = ""
            rex.exec.start({ "/bin/cat", fifo }, {
              detach = true,
              stdout = function(data)
                unread = unread .. data
                while true do
                  local nl = unread:find("\\n", 1, true)
                  if not nl then return end
                  local line = unread:sub(1, nl - 1)
                  unread = unread:sub(nl + 1)
                  if line == "select" then
                    select_target()
                  elseif line == "refresh" then
                    list_and_resolve()
                    if resolved_session_id then inspect_session_icon_and_status(resolved_session_id) end
                  end
                end
              end
            })

            local function on_event(ctx, ev)
              local name = (ev.type == "block_event" and ev.name) or ev.type or ""
              if name == "session_created" or name == "session_destroyed" then
                list_and_resolve()
                return
              end
              local sid = ctx.session_id or ev.session_id
              if not resolved_session_id then resolved_session_id = list_and_resolve() end
              if resolved_session_id and sid and sid ~= resolved_session_id then return end
              emit({ kind = "event", name = name, payload = ev.payload })
            end

            for _, name in ipairs({
              "terminal.process_changed",
              "terminal.program_status_changed",
              "terminal.program_status_removed",
              "terminal.bell",
              "session_created",
              "session_destroyed"
            }) do
              rex.on(name, on_event)
            end
            """

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: self.rexPath)
            var args: [String] = []
            if !self.config.host.isEmpty && self.config.host.lowercased() != "local" {
                args += ["-S", self.config.host]
            }
            args += ["do", "--all", "-e", luaScript]
            proc.arguments = args

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            self.bridgeProcess = proc

            var buffer = Data()
            pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                guard let self else { return }
                let chunk = handle.availableData
                if chunk.isEmpty { return }
                buffer.append(chunk)
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let lineData = buffer.subdata(in: buffer.startIndex..<nl)
                    buffer.removeSubrange(buffer.startIndex...nl)
                    self.handleBridgeLine(lineData)
                }
            }

            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {}

            pipe.fileHandleForReading.readabilityHandler = nil
            if !self.stopRequested {
                DispatchQueue.main.async {
                    self.status = .error
                    self.statusDetail = "reconnecting…"
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    self?.startLuaBridge()
                }
            }
        }
    }

    private func handleBridgeLine(_ data: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let kind = obj["kind"] as? String else { return }

        DispatchQueue.main.async {
            switch kind {
            case "connected":
                if let label = obj["label"] as? String, !label.isEmpty {
                    self.sessionLabel = label
                }
                if self.status == .connecting || self.status == .error {
                    self.status = .idle
                    self.statusDetail = "ready"
                }

            case "sessions":
                let host = (obj["host"] as? String) ?? self.config.host
                if let raw = obj["sessions"] as? [[String: Any]] {
                    let items: [SessionChoice] = raw.compactMap { s in
                        guard let sid = s["session_id"] as? String else { return nil }
                        let label = (s["label"] as? String) ?? sid
                        if host.lowercased() == "local" && label == "orb-spacer" { return nil }
                        return SessionChoice(host: host, sessionId: sid, label: label)
                    }
                    if host.lowercased() == "local" {
                        self.localSessions = items
                    } else {
                        self.remoteSessionsByHost[host] = items
                    }
                }

            case "app":
                if let app = obj["app"] as? String, !app.isEmpty {
                    self.appName = app
                }

            case "status":
                if let app = obj["app"] as? String, !app.isEmpty {
                    self.appName = app
                }
                let state = (obj["state"] as? String) ?? ""
                let msg = (obj["message"] as? String) ?? ""
                self.applyProgramState(state, message: msg, fromLiveEvent: false)

            case "error":
                let detail = (obj["detail"] as? String) ?? "error"
                self.status = .error
                self.statusDetail = detail

            case "event":
                let name = (obj["name"] as? String) ?? ""
                let payload = obj["payload"] as? [String: Any]

                if name.contains("process_changed") {
                    if let fg = payload?["foreground"] as? [String: Any],
                       let app = (fg["argv0"] as? String) ?? (fg["name"] as? String), !app.isEmpty {
                        self.appName = app
                    }
                } else if name.contains("program_status_changed") {
                    if let app = (payload?["effective_app"] as? String) ?? (payload?["app"] as? String), !app.isEmpty {
                        self.appName = app
                    }
                    let state = (payload?["state"] as? String)
                        ?? (payload?["status"] as? String)
                        ?? ""
                    let msg = (payload?["message"] as? String) ?? ""
                    self.applyProgramState(state, message: msg, fromLiveEvent: true)
                } else if name.contains("program_status_removed") {
                    self.status = .idle
                    self.statusDetail = "ready"
                } else if name.contains("bell") {
                    self.status = .blocked
                    self.statusDetail = "needs input"
                    self.hasUnread = true
                }

            default:
                break
            }
        }
    }

    private func applyProgramState(_ state: String, message: String, fromLiveEvent: Bool) {
        switch state.lowercased() {
        case "working", "running", "busy":
            self.status = .working
            self.statusDetail = message.isEmpty ? "working" : message
        case "blocked", "waiting", "needs_input", "attention":
            self.status = .blocked
            self.statusDetail = message.isEmpty ? "needs input" : message
            self.hasUnread = true
        case "error", "failed":
            self.status = .error
            self.statusDetail = message.isEmpty ? "error" : message
            self.hasUnread = true
        case "done":
            self.status = fromLiveEvent ? .done : .idle
            self.statusDetail = message.isEmpty ? (fromLiveEvent ? "done" : "ready") : message
            if fromLiveEvent { self.hasUnread = true }
        case "idle", "ready", "":
            self.status = .idle
            self.statusDetail = message.isEmpty ? "ready" : message
        default:
            self.status = .working
            self.statusDetail = state
        }
    }
}

// MARK: - SwiftUI Orb View

struct OrbSlotView: View {
    @ObservedObject var bridge: RexBridge
    var onClick: () -> Void
    var onContextMenu: (NSEvent) -> Void

    @State private var spinAngle: Double = 0
    @State private var pulse = false
    @State private var isHovering = false

    private var isCompact: Bool {
        bridge.config.placement != .sidebarTop
    }

    private var circleDiameter: CGFloat {
        switch bridge.config.placement {
        case .sidebarTop:  return bridge.config.orbSize
        case .titlebarGap: return 26
        case .topEdgeCap:  return 40
        }
    }

    var body: some View {
        let bgColor = Color(hex: bridge.config.backgroundColor)
        let iconStyle = RexIconCatalog.shared.style(forAppName: bridge.appName)

        ZStack {
            if !isCompact {
                bgColor
            }

            VStack(spacing: 4) {
                ZStack {
                    if bridge.status == .working || bridge.status == .blocked || isHovering {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        bridge.status.ringColor.opacity(pulse ? 0.36 : 0.14),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: circleDiameter * 0.22,
                                    endRadius: circleDiameter * 0.68
                                )
                            )
                            .frame(width: circleDiameter + 14, height: circleDiameter + 14)
                    }

                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [iconStyle.topColor, iconStyle.bottomColor],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        if let nsImg = iconStyle.image {
                            Image(nsImage: nsImg)
                                .renderingMode(.template)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .foregroundColor(iconStyle.glyphColor)
                                .frame(width: circleDiameter * 0.56, height: circleDiameter * 0.56)
                        } else {
                            Image(systemName: "terminal.fill")
                                .font(.system(size: circleDiameter * 0.42, weight: .semibold))
                                .foregroundColor(iconStyle.glyphColor)
                        }
                    }
                    .frame(width: circleDiameter, height: circleDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                bridge.status == .idle ? Color.clear : bridge.status.ringColor.opacity(0.95),
                                lineWidth: isCompact ? 1.8 : 2.2
                            )
                    )
                    .overlay(
                        Group {
                            if bridge.status == .working || bridge.status == .connecting {
                                Circle()
                                    .trim(from: 0.0, to: 0.34)
                                    .stroke(
                                        AngularGradient(
                                            colors: [bridge.status.ringColor.opacity(0.05), bridge.status.ringColor, .white.opacity(0.9)],
                                            center: .center
                                        ),
                                        style: StrokeStyle(lineWidth: isCompact ? 2.0 : 2.5, lineCap: .round)
                                    )
                                    .frame(width: circleDiameter + 4, height: circleDiameter + 4)
                                    .rotationEffect(.degrees(spinAngle))
                            }
                        }
                    )
                    .overlay(
                        Group {
                            if bridge.status == .blocked {
                                Circle()
                                    .stroke(bridge.status.ringColor.opacity(pulse ? 0.85 : 0.15), lineWidth: 2.0)
                                    .frame(width: pulse ? circleDiameter + 10 : circleDiameter + 2,
                                           height: pulse ? circleDiameter + 10 : circleDiameter + 2)
                            }
                        }
                    )
                    .shadow(color: bridge.status.ringColor.opacity(isHovering ? 0.55 : 0.25), radius: isHovering ? 10 : 6)
                    .scaleEffect(bridge.isJumping ? 0.90 : (isHovering ? 1.07 : 1.0))
                    .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isHovering)
                    .animation(.spring(response: 0.18, dampingFraction: 0.65), value: bridge.isJumping)

                    if bridge.hasUnread {
                        let dotSize: CGFloat = isCompact ? 8 : 11
                        let dotOffset = circleDiameter * 0.37
                        Circle()
                            .fill(bridge.status == .blocked
                                  ? Color(red: 0.96, green: 0.62, blue: 0.04)
                                  : Color(red: 0.36, green: 0.66, blue: 1.00))
                            .frame(width: dotSize, height: dotSize)
                            .overlay(Circle().stroke(bgColor, lineWidth: 2))
                            .offset(x: dotOffset, y: -dotOffset)
                    }
                }
                .frame(width: circleDiameter + 10, height: circleDiameter + 8)

                if !isCompact {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(bridge.status.ringColor)
                            .frame(width: 5.5, height: 5.5)
                        Text("\(bridge.sessionLabel) · \(bridge.statusDetail)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(Color(red: 0.70, green: 0.75, blue: 0.84))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, max(0, bridge.config.bottomSpacing))
                }
            }
            .padding(.top, isCompact ? 0 : 4)

            if !isCompact {
                VStack {
                    Spacer()
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 1)
                }
            }
        }
        .onHover { hovering in
            isHovering = hovering
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .overlay(MouseCatcher(onLeftClick: onClick, onRightClick: onContextMenu))
        .onAppear {
            withAnimation(.linear(duration: 1.15).repeatForever(autoreverses: false)) {
                spinAngle = 360
            }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct MouseCatcher: NSViewRepresentable {
    var onLeftClick: () -> Void
    var onRightClick: (NSEvent) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = ClickView()
        v.onLeftClick = onLeftClick
        v.onRightClick = onRightClick
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        if let v = nsView as? ClickView {
            v.onLeftClick = onLeftClick
            v.onRightClick = onRightClick
        }
    }
    final class ClickView: NSView {
        var onLeftClick: (() -> Void)?
        var onRightClick: ((NSEvent) -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { onLeftClick?() }
        override func rightMouseDown(with event: NSEvent) { onRightClick?(event) }
    }
}

// MARK: - Overlay Controller

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var config = OrbConfig.load()
    private lazy var bridge = RexBridge(config: config)
    private var orbPanel: NSPanel!
    private var trackTimer: Timer?
    private var hotKey: GlobalHotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupOrbPanel()
        registerConfiguredHotKey()
        bridge.start()
        syncLaunchAtLogin()

        trackTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            self?.syncToRexWindow()
        }
        syncToRexWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
        bridge.stop()
    }

    private func registerConfiguredHotKey() {
        hotKey?.unregister()
        hotKey = nil
        if let parsed = ParsedHotkey.parse(config.hotkey) {
            hotKey = GlobalHotKey(hotkey: parsed) { [weak self] in
                self?.bridge.jumpToSession()
            }
        }
    }

    private func setupOrbPanel() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: config.sidebarWidth, height: config.effectiveSlotHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false

        let rootView = OrbSlotView(
            bridge: bridge,
            onClick: { [weak self] in self?.bridge.jumpToSession() },
            onContextMenu: { [weak self] event in self?.showContextMenu(event) }
        )
        panel.contentView = NSHostingView(rootView: rootView)
        self.orbPanel = panel
    }

    private func showContextMenu(_ event: NSEvent) {
        bridge.refreshCatalogSync()
        bridge.refreshCatalog()

        let menu = NSMenu()
        let jumpLabel = "Jump to \(config.host) / \(bridge.sessionLabel)"
        let jumpItem = NSMenuItem(title: jumpLabel, action: #selector(menuJump), keyEquivalent: "")
        if let parsed = ParsedHotkey.parse(config.hotkey), !parsed.keyEquivalent.isEmpty {
            jumpItem.keyEquivalent = parsed.keyEquivalent
            jumpItem.keyEquivalentModifierMask = parsed.cocoaModifiers
        }
        menu.addItem(jumpItem)
        menu.addItem(.separator())

        // Connect to Session submenu
        let switchMenu = NSMenu()
        let localHeader = NSMenuItem(title: "This Mac (local)", action: nil, keyEquivalent: "")
        localHeader.isEnabled = false
        switchMenu.addItem(localHeader)

        if bridge.localSessions.isEmpty {
            let empty = NSMenuItem(title: "  (no sessions)", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            switchMenu.addItem(empty)
        } else {
            for s in bridge.localSessions {
                let item = NSMenuItem(title: "  \(s.label)", action: #selector(menuPickSession(_:)), keyEquivalent: "")
                item.representedObject = s
                if config.host.lowercased() == "local" && (config.session == s.label || config.session == s.sessionId) {
                    item.state = .on
                }
                switchMenu.addItem(item)
            }
        }

        var hostsToShow = bridge.remoteHosts
        if config.host.lowercased() != "local" && !hostsToShow.contains(config.host) {
            hostsToShow.insert(config.host, at: 0)
        }

        for host in hostsToShow {
            switchMenu.addItem(.separator())
            let hostHeader = NSMenuItem(title: host, action: nil, keyEquivalent: "")
            hostHeader.isEnabled = false
            switchMenu.addItem(hostHeader)

            if let sessions = bridge.remoteSessionsByHost[host], !sessions.isEmpty {
                for s in sessions {
                    let item = NSMenuItem(title: "  \(s.label)", action: #selector(menuPickSession(_:)), keyEquivalent: "")
                    item.representedObject = s
                    if config.host == host && (config.session == s.label || config.session == s.sessionId) {
                        item.state = .on
                    }
                    switchMenu.addItem(item)
                }
            } else {
                let loadItem = NSMenuItem(title: "  Load sessions from \(host)…", action: #selector(menuLoadHost(_:)), keyEquivalent: "")
                loadItem.representedObject = host
                switchMenu.addItem(loadItem)
            }
        }

        let switchItem = NSMenuItem(title: "Connect to Session", action: nil, keyEquivalent: "")
        switchItem.submenu = switchMenu
        menu.addItem(switchItem)

        // Placement submenu
        let placeMenu = NSMenu()
        for p in OrbPlacement.allCases {
            let item = NSMenuItem(title: p.displayName, action: #selector(menuSetPlacement(_:)), keyEquivalent: "")
            item.representedObject = p.rawValue
            item.state = (config.placement == p) ? .on : .off
            placeMenu.addItem(item)
        }
        let placeItem = NSMenuItem(title: "Placement", action: nil, keyEquivalent: "")
        placeItem.submenu = placeMenu
        menu.addItem(placeItem)

        // Configurable spacing under the orb
        let spaceMenu = NSMenu()
        for sp in [0, 4, 6, 10, 16, 24, 32] {
            let item = NSMenuItem(title: "\(sp) pt", action: #selector(menuSetBottomSpacing(_:)), keyEquivalent: "")
            item.tag = sp
            item.state = Int(config.bottomSpacing) == sp ? .on : .off
            spaceMenu.addItem(item)
        }
        let spaceItem = NSMenuItem(title: "Spacing Under Orb", action: nil, keyEquivalent: "")
        spaceItem.submenu = spaceMenu
        menu.addItem(spaceItem)

        // Sidebar Width submenu
        let widthMenu = NSMenu()
        for w in [210, 225, 238, 250, 270, 290] {
            let item = NSMenuItem(title: "\(w) pt", action: #selector(menuSetWidth(_:)), keyEquivalent: "")
            item.tag = w
            item.state = Int(config.sidebarWidth) == w ? .on : .off
            widthMenu.addItem(item)
        }
        let widthItem = NSMenuItem(title: "Sidebar Width", action: nil, keyEquivalent: "")
        widthItem.submenu = widthMenu
        menu.addItem(widthItem)

        let pinItem = NSMenuItem(title: "Keep Visible Over Other Apps", action: #selector(menuTogglePin), keyEquivalent: "")
        pinItem.state = config.alwaysOnTop ? .on : .off
        menu.addItem(pinItem)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(menuToggleLaunchAtLogin), keyEquivalent: "")
        loginItem.state = config.launchAtLogin ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Edit Config (~/.config/rex/orb.json)", action: #selector(menuEditConfig), keyEquivalent: "")
        menu.addItem(withTitle: "Reload Config", action: #selector(menuReloadConfig), keyEquivalent: "")
        menu.addItem(withTitle: "Reconnect", action: #selector(menuReconnect), keyEquivalent: "")
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let versionItem = NSMenuItem(title: "RexOrb \(version)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(withTitle: "Quit Rex Orb", action: #selector(menuQuit), keyEquivalent: "q")

        NSMenu.popUpContextMenu(menu, with: event, for: orbPanel.contentView!)
    }

    @objc private func menuJump() { bridge.jumpToSession() }

    @objc private func menuPickSession(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? SessionChoice else { return }
        config.host = choice.host
        config.session = choice.label
        config.save()
        bridge.updateConfig(config, reconnect: true)
    }

    @objc private func menuLoadHost(_ sender: NSMenuItem) {
        guard let host = sender.representedObject as? String else { return }
        bridge.fetchSessionsForHost(host)
    }

    @objc private func menuSetPlacement(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let p = OrbPlacement(rawValue: raw) else { return }
        config.placement = p
        config.save()
        bridge.updateConfig(config, reconnect: false)
        syncToRexWindow()
    }

    @objc private func menuSetBottomSpacing(_ sender: NSMenuItem) {
        config.bottomSpacing = CGFloat(sender.tag)
        config.save()
        bridge.updateConfig(config, reconnect: false)
        syncToRexWindow()
    }

    @objc private func menuSetWidth(_ sender: NSMenuItem) {
        config.sidebarWidth = CGFloat(sender.tag)
        config.save()
        bridge.updateConfig(config, reconnect: false)
        syncToRexWindow()
    }

    @objc private func menuTogglePin() {
        config.alwaysOnTop.toggle()
        config.save()
        bridge.updateConfig(config, reconnect: false)
        syncToRexWindow()
    }

    @objc private func menuToggleLaunchAtLogin() {
        config.launchAtLogin.toggle()
        config.save()
        bridge.updateConfig(config, reconnect: false)
        syncLaunchAtLogin()
    }

    private func syncLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            do {
                if config.launchAtLogin {
                    try SMAppService.mainApp.register()
                } else if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Non-fatal: e.g. already registered, or running from a non-/Applications
                // path. The menu checkbox still reflects orb.json; retry on next launch.
            }
        }
    }

    @objc private func menuReconnect() { bridge.restart() }
    @objc private func menuEditConfig() { NSWorkspace.shared.open(OrbConfig.configURL) }
    @objc private func menuReloadConfig() {
        config = OrbConfig.load()
        registerConfiguredHotKey()
        bridge.updateConfig(config, reconnect: true)
        syncLaunchAtLogin()
        syncToRexWindow()
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func syncToRexWindow() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            orbPanel.orderOut(nil)
            return
        }

        guard let rexWin = list.first(where: {
            ($0[kCGWindowOwnerName as String] as? String) == "Rex" &&
            (($0[kCGWindowLayer as String] as? Int) ?? -1) == 0
        }),
        let boundsDict = rexWin[kCGWindowBounds as String] as? [String: CGFloat],
        let rx = boundsDict["X"], let ry = boundsDict["Y"],
        let rw = boundsDict["Width"], let rh = boundsDict["Height"],
        rw > 260, rh > 200 else {
            orbPanel.orderOut(nil)
            return
        }

        let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let isRexOrSelfFront = (frontBundle == "com.superlogical.rex" || frontBundle == Bundle.main.bundleIdentifier || NSApp.isActive)

        if !config.alwaysOnTop && !isRexOrSelfFront {
            orbPanel.orderOut(nil)
            return
        }

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        let targetRect: NSRect

        switch config.placement {
        case .sidebarTop:
            let w = config.sidebarWidth - 2
            let h = config.effectiveSlotHeight
            let targetX = rx + 1
            let targetTopCG = ry + config.titlebarOffset
            let targetY = primaryHeight - targetTopCG - h
            targetRect = NSRect(x: targetX, y: targetY, width: w, height: h)

        case .titlebarGap:
            let box: CGFloat = 40
            let targetX = rx + (config.sidebarWidth * 0.53) - (box / 2)
            let targetTopCG = ry + 1
            let targetY = primaryHeight - targetTopCG - box
            targetRect = NSRect(x: targetX, y: targetY, width: box, height: box)

        case .topEdgeCap:
            let box: CGFloat = 54
            let targetX = rx + (config.sidebarWidth / 2) - (box / 2)
            let targetTopCG = ry - (box / 2)
            let targetY = primaryHeight - targetTopCG - box
            targetRect = NSRect(x: targetX, y: targetY, width: box, height: box)
        }

        if orbPanel.frame != targetRect {
            orbPanel.setFrame(targetRect, display: true)
        }
        if !orbPanel.isVisible {
            orbPanel.orderFront(nil)
        }
    }
}

// MARK: - CLI (--version / --help print before the accessory app starts)

let _rexOrbEarlyCLI: Void = {
    let args = Set(CommandLine.arguments.dropFirst())
    if args.contains("--version") || args.contains("-V") {
        print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0")
        exit(0)
    }
    if args.contains("--help") || args.contains("-h") {
        print("""
        RexOrb — live Rex session orb overlay (menu-bar-less accessory app)

        Usage:
          open /Applications/RexOrb.app            Launch normally
          open /Applications/RexOrb.app --args --version   Print version
          Right-click the orb for: Jump, Connect to Session, Placement,
            Spacing, Sidebar Width, Keep Visible, Launch at Login,
            Edit/Reload Config, Reconnect, Quit.

        Config: ~/.config/rex/orb.json (right-click orb → Reload Config)
        Docs:   https://github.com/alecharmon/rex-orb
        """)
        exit(0)
    }
}()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
