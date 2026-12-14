import SwiftUI

private var includesSki: Bool { Bundle.main.object(forInfoDictionaryKey: "CairnSki") as? Bool == true }

@main
struct CairnInstaller: App {
    var body: some Scene {
        Window("Cairn", id: "cairn") {
            InstallView()
                .frame(width: 472)
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
    }
}

struct InstallView: View {
    private let lime = Color(red: 0.77, green: 0.99, blue: 0.38)
    private let device = Bundle.main.object(forInfoDictionaryKey: "CairnDevice") as? String ?? ""
    private let deviceName = Bundle.main.object(forInfoDictionaryKey: "CairnModel") as? String ?? "Garmin"
    private var packages: [String] { includesSki ? ["CAIRN.PRG", "CAIRNSKI.PRG"] : ["CAIRN.PRG"] }
    private let resources = Bundle.main.resourceURL!
    @StateObject private var model = InstallState()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Image(systemName: "mountain.2.fill").font(.title2)
                Text("CAIRN").tracking(4).bold()
                Spacer()
                Text("GARMIN  /  09").tracking(2).font(.caption.monospaced())
            }.foregroundStyle(lime)
            VStack(alignment: .leading, spacing: 6) {
                Text("Cairn").font(.system(size: 34, weight: .bold))
                Text(deviceName).foregroundStyle(.secondary).lineLimit(2).help(deviceName)
            }
            HStack(spacing: 4) {
                ForEach(["Watch", "Projects", "Shortcuts"], id: \.self) { tab in
                    let selected = model.tab == tab
                    Button {
                        model.status = ""
                        model.installed = false
                        model.tab = tab
                        if tab == "Projects" { model.load() }
                        if tab == "Shortcuts" { model.refreshActions() }
                    } label: {
                        Text(tab).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                            .foregroundStyle(selected ? .black : .white)
                            .background(selected ? lime : Color.clear, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(.white.opacity(0.08), in: Capsule()).disabled(model.busy)
            if model.tab == "Watch" {
                instructions
            } else if model.tab == "Shortcuts" {
                actions
            } else {
                projects
            }
            if !model.status.isEmpty {
                Text(model.status).foregroundStyle(model.installed ? lime : .white).fixedSize(horizontal: false, vertical: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            }
            if model.tab == "Watch" {
                controls
            }
        }.padding(32).background(Color(red: 0.04, green: 0.07, blue: 0.08))
            .onDisappear { model.keepAwake(false) }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Wrist shortcuts").font(.headline)
            Text("Press START on an empty keyboard. Pick a shortcut, edit the prompt and review it on your watch.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            ForEach($model.actions) { $item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Label", text: $item.title).foregroundStyle(lime).font(.headline)
                        Text("\(item.text.utf16.count)/500").foregroundStyle(item.valid ? Color.secondary : Color.orange)
                            .font(.caption.monospacedDigit())
                    }
                    TextField("Prompt", text: $item.text, axis: .vertical).lineLimit(2...4)
                }.textFieldStyle(.plain).padding(12)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }
            HStack {
                if model.conflict {
                    Button("Discard edits and reload") { model.loadActions() }.buttonStyle(.link)
                } else {
                    Button("Restore defaults") { model.loadActions(defaults: true) }.buttonStyle(.link)
                }
                Spacer()
                Button { model.saveActions() } label: {
                    Text("Save shortcuts").bold().padding(.horizontal, 22).padding(.vertical, 9)
                        .background(lime, in: Capsule()).foregroundStyle(.black)
                }.buttonStyle(.plain).disabled(!model.valid)
            }
            if !model.valid { Text("Enter a label up to 18 characters and a one-line prompt up to 500 characters.").foregroundStyle(.orange) }
        }
    }

    private var projects: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Show all projects", isOn: Binding(get: { model.browseAll }, set: model.setBrowseAll))
                .font(.headline).toggleStyle(.switch).tint(.green).disabled(!model.hasCatalog)
            Text(model.browseAll
                ? "You can read all \(model.options.count) projects. Turn on a project below to start threads and reply from your watch."
                : "Only the projects you turn on below appear on your watch. You can start threads and reply in each one.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            Text("Allow replies and new threads").font(.headline)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(model.options, id: \.self) { path in
                        let enabled = model.allowed.contains(path)
                        HStack(spacing: 12) {
                            Image(systemName: "folder").foregroundStyle(enabled ? lime : Color.secondary)
                            Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1)
                            Spacer()
                            Toggle("", isOn: Binding(get: { model.allowed.contains(path) },
                                set: { value in model.change(path: path, enabled: value) }))
                                .toggleStyle(.switch).labelsHidden().tint(Color.green)
                                .disabled(!model.hasCatalog || (enabled && model.allowed.count == 1))
                        }.padding(.horizontal, 12).frame(height: 40)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10)).help(path)
                    }
                }
            }.frame(height: min(CGFloat(model.options.count) * 46, 284))
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Connect your watch via USB in MTP mode.", systemImage: "cable.connector")
            Label("Quit Garmin Express before installing.", systemImage: "xmark.app")
            Label("Leave the lid open and Tailscale connected.", systemImage: "wifi")
            Toggle(isOn: Binding(get: { model.awakeUntil != nil }, set: model.keepAwake)) {
                if let until = model.awakeUntil {
                    Text("Awake until \(until.formatted(date: .omitted, time: .shortened)) while Cairn is open")
                } else {
                    Text("Keep Mac awake for 8 hours")
                }
            }.toggleStyle(.switch).tint(.green)
            if includesSki {
                Divider()
                HStack {
                    Label("Cairn Ski", systemImage: "figure.skiing.downhill").font(.headline).foregroundStyle(lime)
                    Spacer()
                    Button("Preview Ski") { simulate("CAIRNSKI.PRG") }.disabled(model.busy)
                }
                Text("Add Cairn Ski to a Ski data screen. Pick a thread on your watch and tap Follow 8h to see its status while recording.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.font(.system(size: 14)).foregroundStyle(.white.opacity(0.9))
    }

    private var controls: some View {
        VStack(spacing: 16) {
            HStack {
                Button { install() } label: {
                    Text(model.busy ? "Verifying…" : (model.installed ? "Verify again" : "Install or update"))
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(lime, in: Capsule()).foregroundStyle(.black)
                }.buttonStyle(.plain).disabled(model.busy)
                Button("Preview watch") { simulate("CAIRN.PRG") }.controlSize(.large).disabled(model.busy)
            }
            HStack {
                Button("Test connection") { Task { await model.checkConnection() } }
                    .buttonStyle(.link).foregroundStyle(lime).disabled(model.busy)
                Spacer()
                Button("Show files") {
                    NSWorkspace.shared.activateFileViewerSelecting(packages.map { resources.appendingPathComponent($0) })
                }.buttonStyle(.link).foregroundStyle(.secondary)
            }
        }
    }

    private func install() {
        model.busy = true
        model.installed = false
        model.status = "Checking your watch. Leave the USB cable connected."
        let root = resources
        let names = packages
        Task {
            let result = await Task.detached {
                let task = Process()
                let output = Pipe()
                task.executableURL = root.deletingLastPathComponent().appendingPathComponent("MacOS/transfer")
                task.arguments = names.map { root.appendingPathComponent($0).path }
                task.standardOutput = output
                task.standardError = FileHandle.nullDevice
                do { try task.run() } catch { return (false, "Could not start the USB transfer.") }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                return (task.terminationStatus == 0, text.isEmpty ? "USB error. Check libmtp and try again." : text)
            }.value
            (model.installed, model.status) = result
            model.busy = false
        }
    }

    private func simulate(_ name: String) {
        model.busy = true
        model.installed = false
        Task {
            defer { model.busy = false }
            do {
                let config = URL.homeDirectory.appendingPathComponent("Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")
                let sdk = try String(contentsOf: config, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
                let bin = URL(fileURLWithPath: sdk).appendingPathComponent("bin")
                _ = try await NSWorkspace.shared.openApplication(at: bin.appendingPathComponent("ConnectIQ.app"), configuration: .init())
                let task = Process()
                task.executableURL = bin.appendingPathComponent("monkeydo")
                task.arguments = [resources.appendingPathComponent(name).path, device]
                task.terminationHandler = { process in
                    if process.terminationStatus != 0 {
                        Task { @MainActor in model.status = "Open the Connect IQ simulator and try again." }
                    }
                }
                try task.run()
                model.status = name == "CAIRNSKI.PRG" ? "Cairn Ski shows live counts from your selected projects." : "This preview uses your live projects. Confirming a prompt starts real work."
            } catch {
                model.status = "Connect IQ is missing. Check your Garmin SDK installation."
            }
        }
    }
}


struct QuickAction: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    var values: [String:String] {
        ["title": title.trimmingCharacters(in: .whitespacesAndNewlines),
         "text": text.trimmingCharacters(in: .whitespacesAndNewlines)]
    }
    var valid: Bool {
        (1...18).contains(values["title"]!.utf16.count) && (1...500).contains(values["text"]!.utf16.count) &&
            values.values.allSatisfy { $0.rangeOfCharacter(from: .controlCharacters) == nil }
    }
}

@MainActor
final class InstallState: ObservableObject {
    @Published var status = ""
    @Published var busy = false
    @Published var installed = false
    @Published private(set) var awakeUntil: Date?
    private var wakeTask: Task<Void, Never>?
    private var activity: NSObjectProtocol?

    func keepAwake(_ on: Bool) {
        wakeTask?.cancel()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        awakeUntil = nil
        guard on else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled], reason: "Cairn ski day")
        awakeUntil = Date().addingTimeInterval(8 * 3600)
        wakeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8 * 3600)) } catch { return }
            self?.keepAwake(false)
        }
    }

    @Published var tab = "Watch"
    @Published var allowed: [String] = []
    @Published var options: [String] = []
    @Published var actions: [QuickAction] = []
    private var originalActions: [[String:String]]?
    private var loadedActions: [[String:String]] = []
    @Published var conflict = false
    var valid: Bool { actions.count == 3 && actions.allSatisfy(\.valid) }
    @Published var hasCatalog = false
    @Published var browseAll = false
    private let file = URL.homeDirectory.appendingPathComponent("Library/Application Support/Cairn/config.json")

    private func config() throws -> [String:Any] {
        let data = try Data(contentsOf: file)
        guard let config = try JSONSerialization.jsonObject(with: data) as? [String:Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return config
    }

    func load() {
        do {
            let config = try config()
            guard let enabled = config["projects"] as? [String] else { throw CocoaError(.fileReadCorruptFile) }
            allowed = enabled
            browseAll = config["browseAll"] as? Bool ?? false
            let catalog = config["catalog"] as? [String:String] ?? [:]
            hasCatalog = !catalog.isEmpty
            if !hasCatalog { status = "Refresh the project catalog on this Mac." }
            options = enabled + catalog.keys.filter { !enabled.contains($0) }.sorted {
                URL(fileURLWithPath: $0).lastPathComponent.localizedStandardCompare(
                    URL(fileURLWithPath: $1).lastPathComponent) == .orderedAscending
            }
        } catch { status = "Local settings are unavailable." }
    }

    private func write(_ config: [String:Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    func refreshActions() {
        if actions.map(\.values) == loadedActions { loadActions() }
    }

    func loadActions(defaults: Bool = false) {
        do {
            status = ""
            let saved = try config()["quick"] as? [[String:String]]
            let url = Bundle.main.url(forResource: "quick", withExtension: "json")!
            let examples = try JSONDecoder().decode([[String:String]].self, from: Data(contentsOf: url))
            if !defaults {
                originalActions = saved
                loadedActions = saved ?? examples
                conflict = false
            }
            actions = (defaults ? examples : saved ?? examples).map {
                QuickAction(title: $0["title"] ?? "", text: $0["text"] ?? "")
            }
        } catch { status = "Could not load shortcuts." }
    }

    func saveActions() {
        guard valid else { return }
        do {
            var config = try config()
            guard (config["quick"] as? [[String:String]]) == originalActions else {
                conflict = true
                status = "Your shortcuts changed on your phone. Copy your edits before reloading."
                return
            }
            config["quick"] = actions.map(\.values)
            try write(config)
            loadedActions = actions.map(\.values)
            originalActions = loadedActions
            conflict = false
            status = "Saved. Tap the peak on your watch to sync."
        } catch { status = "Could not save your shortcuts." }
    }

    func setBrowseAll(_ enabled: Bool) {
        do {
            var config = try config()
            config["browseAll"] = enabled
            try write(config)
            browseAll = enabled
            status = "Tap the peak on your watch to refresh."
        } catch { status = "Could not save your selection." }
    }

    func change(path: String, enabled: Bool) {
        do {
            var config = try config()
            guard (config["projects"] as? [String]) == allowed, options.contains(path) else {
                load()
                status = "The project list changed. Try again."
                return
            }
            let next = enabled ? allowed + [path] : allowed.filter { $0 != path }
            let names = Set(next.map { URL(fileURLWithPath: $0).lastPathComponent })
            guard !next.isEmpty, names.count == next.count else { return }
            config["projects"] = next
            try write(config)
            allowed = next
            status = ""
        } catch {
            load()
            status = "Could not save your selection."
        }
    }

    func checkConnection() async {
        busy = true
        installed = false
        status = "Testing connection…"
        defer { busy = false }
        do {
            let config = try config()
            guard let origin = config["origin"] as? String, let key = config["watchKey"] as? String,
                  let url = URL(string: origin + "/watch"), url.scheme == "https",
                  url.host?.hasSuffix(".ts.net") == true else { throw URLError(.badURL) }
            var req = URLRequest(url: url, timeoutInterval: 12)
            req.httpMethod = "POST"
            req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("diagnostic", forHTTPHeaderField: "X-Cairn")
            req.httpBody = Data(#"{"op":"board"}"#.utf8)
            let (data, response) = try await URLSession.shared.data(for: req)
            struct Board: Decodable {
                let total: Int
                let running: Int
                let waiting: Int
                let partial: Bool?
                let boardAge: Int?
                let skiAge: Int?
            }
            func age(_ seconds: Int?) -> String {
                guard let seconds else { return "no sync yet" }
                if seconds < 60 { return "now" }
                if seconds < 3600 { return "\(seconds/60) min ago" }
                return "\(seconds/3600) h ago"
            }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let board = try JSONDecoder().decode(Board.self, from: data)
            let source = board.partial == true ? "Partial sync" : "Mac"
            status = "\(source)  ·  \(board.total) \(board.total == 1 ? "thread" : "threads")  ·  \(board.running) running  ·  \(board.waiting) waiting\n" +
                "Via phone  ·  Cairn \(age(board.boardAge))" + (includesSki ? "  ·  Ski \(age(board.skiAge))" : "")
        } catch {
            status = "Connection failed. Check Tailscale and the bridge on your Mac."
        }
    }
}
