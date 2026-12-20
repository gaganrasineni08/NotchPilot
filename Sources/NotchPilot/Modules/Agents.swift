import SwiftUI
import AppKit
import Network

/// A permission request from Claude Code (via its PermissionRequest hook) waiting for a decision.
struct AgentRequest: Identifiable {
    let id = UUID()
    let source: String
    let tool: String
    let summary: String
    let cwd: String
    let received = Date()
    let respond: (Data) -> Void
}

struct AgentEvent: Identifiable {
    let id = UUID()
    let source: String
    let text: String
    let cwd: String
    let date = Date()
}

final class AgentStore: ObservableObject {
    static let shared = AgentStore()
    @Published var pending: [AgentRequest] = []
    @Published var events: [AgentEvent] = []
    @Published var serverStatus = "Stopped"
    @Published var alwaysAllow: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "alwaysAllowTools") ?? []) {
        didSet { UserDefaults.standard.set(Array(alwaysAllow), forKey: "alwaysAllowTools") }
    }
    let server = LocalServer()

    func start() {
        guard AppSettings.shared.isOn(.agents) else { serverStatus = "Off"; return }
        server.start(port: UInt16(AppSettings.shared.agentPort))
    }

    // MARK: incoming

    @MainActor func handlePermission(_ body: Data, respond: @escaping (Data) -> Void, onClose: @escaping (@escaping () -> Void) -> Void) {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let tool = json["tool_name"] as? String ?? "Tool"
        let input = json["tool_input"] as? [String: Any] ?? [:]
        let cwd = json["cwd"] as? String ?? ""

        if alwaysAllow.contains(tool) {
            respond(Self.decision(allow: true))
            log(source: "Claude Code", text: "Auto-allowed \(tool)", cwd: cwd)
            return
        }

        let req = AgentRequest(source: "Claude Code", tool: tool, summary: Self.summarize(tool, input), cwd: cwd, respond: respond)
        pending.append(req)
        let id = req.id
        // If Claude Code gives up (user answered in the terminal, hook timed out), drop the card.
        onClose { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.drop(id) } }
        }
        if AppSettings.shared.autoOpenOnAgentRequest {
            NotchController.shared.expand(.agents, auto: true)
        }
        haptic()
        NSSound(named: "Tink")?.play()
    }

    @MainActor func handleEvent(_ body: Data, source: String) {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let cwd = json["cwd"] as? String ?? (json["cwd"] as? [String])?.first ?? ""
        let event = json["hook_event_name"] as? String ?? json["type"] as? String ?? ""
        var text: String
        switch event {
        case "Stop": text = "Finished responding"
        case "Notification": text = json["message"] as? String ?? "Needs your attention"
        case "agent-turn-complete":
            text = (json["last-assistant-message"] as? String).map { String($0.prefix(120)) } ?? "Turn complete"
        default: text = json["message"] as? String ?? event
        }
        log(source: source, text: text, cwd: cwd)
        let project = URL(fileURLWithPath: cwd).lastPathComponent
        onMain {
            NotchController.shared.showFlash(Flash(icon: "sparkles", text: project.isEmpty ? "Done" : project,
                                                   color: source == "Codex" ? .cyan : .orange), seconds: 4)
        }
        Notifier.post(title: "\(source)\(project.isEmpty ? "" : " · \(project)")", body: text)
    }

    private func log(source: String, text: String, cwd: String) {
        events.insert(AgentEvent(source: source, text: text, cwd: cwd), at: 0)
        if events.count > 30 { events.removeLast() }
    }

    // MARK: decisions

    @MainActor func decide(_ r: AgentRequest, allow: Bool, always: Bool = false) {
        if always { alwaysAllow.insert(r.tool) }
        r.respond(Self.decision(allow: allow))
        log(source: r.source, text: "\(allow ? "Allowed" : "Denied") \(r.tool): \(r.summary.prefix(60))", cwd: r.cwd)
        drop(r.id)
    }

    /// Hand the decision back to the terminal prompt.
    @MainActor func defer_(_ r: AgentRequest) {
        r.respond(Data("{}".utf8))
        drop(r.id)
    }

    @MainActor private func drop(_ id: UUID) {
        guard pending.contains(where: { $0.id == id }) else { return }
        pending.removeAll { $0.id == id }
        if pending.isEmpty { NotchController.shared.autoReasonResolved() }
    }

    static func decision(allow: Bool) -> Data {
        var d: [String: Any] = ["behavior": allow ? "allow" : "deny"]
        if !allow { d["message"] = "Denied from NotchPilot" }
        let out: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": d]]
        return (try? JSONSerialization.data(withJSONObject: out)) ?? Data("{}".utf8)
    }

    static func summarize(_ tool: String, _ input: [String: Any]) -> String {
        if let c = input["command"] as? String { return c }
        if let p = input["file_path"] as? String { return p }
        if let u = input["url"] as? String { return u }
        if let p = input["pattern"] as? String { return p }
        if let data = try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys]),
           let s = String(data: data, encoding: .utf8) { return String(s.prefix(300)) }
        return ""
    }

    // MARK: install hooks

    static var hookDir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".notchpilot", isDirectory: true) }

    @discardableResult
    func writeScripts() throws -> (permission: String, event: String, codex: String) {
        let port = AppSettings.shared.agentPort
        let fm = FileManager.default
        try fm.createDirectory(at: Self.hookDir, withIntermediateDirectories: true)
        let perm = Self.hookDir.appendingPathComponent("claude-permission.sh")
        let event = Self.hookDir.appendingPathComponent("claude-event.sh")
        let codex = Self.hookDir.appendingPathComponent("codex-notify.sh")
        try """
        #!/bin/sh
        # NotchPilot: forwards Claude Code permission requests to the notch and prints the decision.
        # If NotchPilot is not running, prints nothing so Claude Code asks in the terminal as usual.
        curl -s --max-time 590 -X POST -H 'Content-Type: application/json' --data-binary @- http://127.0.0.1:\(port)/claude/permission 2>/dev/null
        exit 0
        """.write(to: perm, atomically: true, encoding: .utf8)
        try """
        #!/bin/sh
        curl -s --max-time 2 -X POST -H 'Content-Type: application/json' --data-binary @- http://127.0.0.1:\(port)/claude/event >/dev/null 2>&1
        exit 0
        """.write(to: event, atomically: true, encoding: .utf8)
        try """
        #!/bin/sh
        # Codex passes the notification JSON as the first argument.
        curl -s --max-time 2 -X POST -H 'Content-Type: application/json' --data-binary "$1" http://127.0.0.1:\(port)/codex/notify >/dev/null 2>&1
        exit 0
        """.write(to: codex, atomically: true, encoding: .utf8)
        for u in [perm, event, codex] {
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: u.path)
        }
        return (perm.path, event.path, codex.path)
    }

    /// Adds NotchPilot hooks to ~/.claude/settings.json (keeps a .bak copy of the original).
    func installClaudeHooks() throws -> String {
        let scripts = try writeScripts()
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("settings.json")
        var root: [String: Any] = [:]
        if let data = try? Data(contentsOf: file) {
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw NSError(domain: "NotchPilot", code: 1, userInfo: [NSLocalizedDescriptionKey: "~/.claude/settings.json is not a JSON object"])
            }
            root = obj
            try? fm.removeItem(at: dir.appendingPathComponent("settings.json.notchpilot.bak"))
            try fm.copyItem(at: file, to: dir.appendingPathComponent("settings.json.notchpilot.bak"))
        }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        func set(_ event: String, _ command: String, timeout: Int?, matcher: String?) {
            var groups = (hooks[event] as? [[String: Any]]) ?? []
            groups.removeAll { g in
                ((g["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String)?.contains(".notchpilot/") == true }
            }
            var h: [String: Any] = ["type": "command", "command": command]
            if let timeout { h["timeout"] = timeout }
            var g: [String: Any] = ["hooks": [h]]
            if let matcher { g["matcher"] = matcher }
            groups.append(g)
            hooks[event] = groups
        }
        set("PermissionRequest", scripts.permission, timeout: 600, matcher: "*")
        set("Stop", scripts.event, timeout: 5, matcher: nil)
        set("Notification", scripts.event, timeout: 5, matcher: nil)
        root["hooks"] = hooks
        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try out.write(to: file, options: .atomic)
        return file.path
    }

    func uninstallClaudeHooks() throws {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        guard let data = try? Data(contentsOf: file),
              var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var hooks = root["hooks"] as? [String: Any] else { return }
        for (k, v) in hooks {
            guard var groups = v as? [[String: Any]] else { continue }
            groups.removeAll { g in
                ((g["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String)?.contains(".notchpilot/") == true }
            }
            hooks[k] = groups.isEmpty ? nil : groups
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try out.write(to: file, options: .atomic)
    }

    var claudeHooksInstalled: Bool {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        guard let s = try? String(contentsOf: file, encoding: .utf8) else { return false }
        return s.contains(".notchpilot/claude-permission.sh")
    }
}

// MARK: - Tiny localhost HTTP server (127.0.0.1 only)

final class LocalServer {
    private var listener: NWListener?

    func start(port: UInt16) {
        listener?.cancel()
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.allowLocalEndpointReuse = true
        guard let p = NWEndpoint.Port(rawValue: port), let l = try? NWListener(using: params, on: p) else {
            AgentStore.shared.serverStatus = "Port \(port) unavailable"
            return
        }
        l.stateUpdateHandler = { state in
            DispatchQueue.main.async {
                switch state {
                case .ready: AgentStore.shared.serverStatus = "Listening on 127.0.0.1:\(port)"
                case .failed(let e): AgentStore.shared.serverStatus = "Error: \(e.localizedDescription)"
                default: break
                }
            }
        }
        l.newConnectionHandler = { [weak self] conn in
            conn.start(queue: .main)
            self?.read(conn, Data())
        }
        l.start(queue: .main)
        listener = l
    }

    func stop() { listener?.cancel(); listener = nil }

    private func read(_ conn: NWConnection, _ buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, complete, error in
            var buf = buffer
            if let data { buf.append(data) }
            if let req = HTTPRequest(buf) {
                self?.route(req, conn)
            } else if complete || error != nil {
                conn.cancel()
            } else {
                self?.read(conn, buf)
            }
        }
    }

    private func route(_ req: HTTPRequest, _ conn: NWConnection) {
        // Connections run on the main queue.
        MainActor.assumeIsolated { routeOnMain(req, conn) }
    }

    @MainActor private func routeOnMain(_ req: HTTPRequest, _ conn: NWConnection) {
        switch (req.method, req.path) {
        case ("POST", "/claude/permission"):
            var answered = false
            AgentStore.shared.handlePermission(req.body, respond: { data in
                guard !answered else { return }
                answered = true
                Self.reply(conn, data)
            }, onClose: { closed in
                // Watch for the client hanging up while we wait.
                func watch() {
                    conn.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, complete, error in
                        if complete || error != nil { if !answered { answered = true; closed(); conn.cancel() } }
                        else { watch() }
                    }
                }
                watch()
            })
        case ("POST", "/claude/event"):
            AgentStore.shared.handleEvent(req.body, source: "Claude Code")
            Self.reply(conn, Data("{}".utf8))
        case ("POST", "/codex/notify"):
            AgentStore.shared.handleEvent(req.body, source: "Codex")
            Self.reply(conn, Data("{}".utf8))
        case ("GET", let path) where path.hasPrefix("/open"):
            // /open, /open/<module>, /close: lets Shortcuts, Raycast or scripts drive the notch.
            let name = path.split(separator: "/").dropFirst().first.map(String.init)
            NotchController.shared.expand(name.flatMap(Module.init(rawValue:)))
            NotchController.shared.pinned = true
            Self.reply(conn, Data(#"{"ok":true}"#.utf8))
        case ("GET", "/close"):
            NotchController.shared.pinned = false
            NotchController.shared.collapse()
            Self.reply(conn, Data(#"{"ok":true}"#.utf8))
        case ("GET", "/health"):
            Self.reply(conn, Data(#"{"ok":true,"app":"NotchPilot"}"#.utf8))
        default:
            Self.reply(conn, Data(#"{"error":"not found"}"#.utf8), status: "404 Not Found")
        }
    }

    static func reply(_ conn: NWConnection, _ body: Data, status: String = "200 OK") {
        var out = Data("HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }
}

struct HTTPRequest {
    let method: String
    let path: String
    let body: Data

    init?(_ data: Data) {
        guard let sep = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[..<sep.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let first = lines.first?.split(separator: " ") ?? []
        guard first.count >= 2 else { return nil }
        var length = 0
        for l in lines.dropFirst() {
            let kv = l.split(separator: ":", maxSplits: 1)
            if kv.count == 2, kv[0].lowercased() == "content-length" {
                length = Int(kv[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        let bodyStart = sep.upperBound
        guard data.count - bodyStart >= length else { return nil }
        method = String(first[0])
        path = String(first[1]).components(separatedBy: "?")[0]
        body = data.subdata(in: bodyStart..<(bodyStart + length))
    }
}

// MARK: - View

struct AgentsView: View {
    @ObservedObject var a = AgentStore.shared

    var body: some View {
        if let r = a.pending.first {
            RequestCard(r: r, more: a.pending.count - 1)
        } else if a.events.isEmpty {
            VStack(spacing: 8) {
                EmptyHint(icon: "sparkles", text: a.claudeHooksInstalled
                          ? "Waiting for Claude Code. Permission prompts will appear here."
                          : "Connect Claude Code in Settings → AI Agents\nto approve tool calls from the notch.")
                if !a.claudeHooksInstalled {
                    Button("Open AI Agent settings") { SettingsWindow.shared.show(tab: "agents") }.buttonStyle(.bordered)
                }
            }
        } else {
            ScrollView {
                VStack(spacing: 5) {
                    ForEach(a.events) { e in
                        HStack(spacing: 8) {
                            Image(systemName: e.source == "Codex" ? "terminal" : "sparkles")
                                .foregroundStyle(e.source == "Codex" ? .cyan : .orange)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.text).font(.system(size: 12)).lineLimit(2)
                                Text("\(e.source) · \(URL(fileURLWithPath: e.cwd).lastPathComponent)")
                                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                            }
                            Spacer()
                            Text(e.date, style: .time).font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
                        }
                        .padding(6)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}

struct RequestCard: View {
    var r: AgentRequest
    var more: Int
    @ObservedObject var a = AgentStore.shared

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.orange)
                    Text("\(r.source) wants to use ").foregroundStyle(.white.opacity(0.7)) + Text(r.tool).bold()
                    Spacer()
                    if more > 0 { Text("+\(more) more").font(.system(size: 10)).foregroundStyle(.orange) }
                    Text(URL(fileURLWithPath: r.cwd).lastPathComponent).font(.system(size: 10))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .font(.system(size: 12))
                ScrollView {
                    Text(r.summary).font(.system(size: 12, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .padding(8)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                HStack(spacing: 8) {
                    Button { a.decide(r, allow: true) } label: { Label("Allow", systemImage: "checkmark").frame(minWidth: 80) }
                        .buttonStyle(.borderedProminent).tint(.green).keyboardShortcut(.return, modifiers: [])
                    Button { a.decide(r, allow: false) } label: { Label("Deny", systemImage: "xmark").frame(minWidth: 70) }
                        .buttonStyle(.borderedProminent).tint(.red)
                    Button("Always allow \(r.tool)") { a.decide(r, allow: true, always: true) }.buttonStyle(.bordered)
                    Spacer()
                    Button("Ask in terminal") { a.defer_(r) }.buttonStyle(.plain)
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
                .controlSize(.large)
            }
        }
    }
}
