// App entry point and state for the unofficial macOS port of the StarCraft II Custom Campaign Manager.

import SwiftUI
import AppKit

@main
struct CCMApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Custom Campaign Manager") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 1000, minHeight: 800)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 980)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Campaign…") { model.showImporter = true }
                    .keyboardShortcut("o")
                Button("Reload") { model.reload() }
                    .keyboardShortcut("r")
                Button("Launch StarCraft II") { model.launchGame() }
                    .keyboardShortcut("l")
            }
            CommandGroup(replacing: .appInfo) {
                Button("About SC2 Campaign Manager") { model.showAbout() }
                Divider()
                Button("Check for Updates…") { model.checkForUpdates(manual: true) }
                Toggle("Check for Updates Automatically", isOn: $model.autoUpdateCheck)
            }
            CommandGroup(replacing: .help) {
                Button("How It Works") { model.showHelp = true }
                    .keyboardShortcut("?")
                Button("Copy Log") { model.copyLog() }
            }
        }
    }
}

// MARK: - Model

struct LogLine: Identifiable {
    let id = UUID()
    let text: String
    var isError: Bool { text.hasPrefix("ERROR") || text.hasPrefix("FAILED") }
    var isWarning: Bool { text.hasPrefix("WARNING") }
}

/// An action that waits for the user to confirm, because StarCraft II is running.
struct PendingAction: Identifiable {
    let id = UUID()
    let title: String
    let run: () -> Void
}

/// Offer to install a campaign right after it was imported or updated.
struct ActivateOffer: Identifiable {
    let id = UUID()
    let mod: CampaignMod
    let title: String
    let message: String
}

/// A campaign the app installed whose files have since disappeared from Maps/Campaign
/// (a game update or Battle.net's "Scan and Repair" can do that).
struct MissingInstall {
    let title: String
    let version: String
    /// The same campaign in the library, if it is still there.
    let mod: CampaignMod?
}

struct AvailableUpdate {
    let version: String
    let url: URL
}

@MainActor
final class AppModel: ObservableObject {
    @Published var gameFolder: URL?
    @Published var mods: [Campaign: [CampaignMod]] = [:]
    @Published var selection: [Campaign: String] = [:]
    @Published var active: [Campaign: CampaignMod] = [:]
    @Published var warnings: Set<Campaign> = []
    @Published var missing: [Campaign: MissingInstall] = [:]
    @Published var log: [LogLine] = []
    @Published var busy = false
    @Published var progressText: String?
    @Published var progressValue: Double?
    @Published var gameRunning = false
    @Published var showImporter = false
    @Published var activateOffer: ActivateOffer?
    @Published var askDelete: CampaignMod?
    @Published var confirmWhileRunning: PendingAction?
    @Published var showHelp = false
    @Published var dropTargeted = false
    @Published var consoleExpanded = false
    @Published var update: AvailableUpdate?
    @Published var autoUpdateCheck = UserDefaults.standard.object(forKey: "autoUpdateCheck") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoUpdateCheck, forKey: "autoUpdateCheck") }
    }
    /// The campaign that was just activated; drives the "ready to play" banner.
    @Published var justActivated: CampaignMod?

    private var manager: CampaignManager?
    private var observers: [NSObjectProtocol] = []
    private static let folderKey = "gameFolder"
    private static let welcomeKey = "welcomeShown"
    private static let lastUpdateCheckKey = "lastUpdateCheck"

    /// "beta" / "alpha" for pre-release builds, nil for a final release.
    static var channel: String? { Version.channel(version) }
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    /// "owner/repo" on GitHub, set by build.sh; empty disables update checks.
    static let updateRepo = (Bundle.main.object(forInfoDictionaryKey: "CCMUpdateRepo") as? String) ?? ""

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.folderKey).map { URL(fileURLWithPath: $0) }
        let candidates = [saved,
                          URL(fileURLWithPath: "/Applications/StarCraft II"),
                          FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/StarCraft II")]
        if let found = candidates.compactMap({ $0 }).first(where: CampaignManager.looksLikeGameFolder) {
            setGameFolder(found)
        } else {
            append("StarCraft II was not found in /Applications. Use “Change…” to choose its folder.")
        }
        watchGame()
        if !UserDefaults.standard.bool(forKey: Self.welcomeKey) { showHelp = true }
        checkForUpdates(manual: false)
    }

    func append(_ text: String) { log.append(LogLine(text: text)) }

    var hasAnyMods: Bool { mods.values.contains { !$0.isEmpty } }

    func helpClosed() { UserDefaults.standard.set(true, forKey: Self.welcomeKey) }

    func setGameFolder(_ url: URL) {
        gameFolder = url
        UserDefaults.standard.set(url.path, forKey: Self.folderKey)
        let m = CampaignManager(base: url, log: { [weak self] msg in
            DispatchQueue.main.async { self?.append(msg) }
        })
        m.progress = { [weak self] text, value in
            DispatchQueue.main.async {
                guard let self, self.busy else { return }
                self.progressText = text
                self.progressValue = value
            }
        }
        manager = m
        append("Found StarCraft II at \(url.path)")
        refreshRunning()
        reload()
    }

    func chooseGameFolder() {
        let panel = NSOpenPanel()
        panel.message = "Choose your StarCraft II folder (the one that contains “StarCraft II.app”)."
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.folder, .application]
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, var url = panel.url else { return }
        if url.pathExtension == "app" { url.deleteLastPathComponent() }
        if !CampaignManager.looksLikeGameFolder(url) {
            let alert = NSAlert()
            alert.messageText = "This doesn’t look like a StarCraft II folder"
            alert.informativeText = "\(url.path) has no “StarCraft II.app”, “SC2Data” or “Versions” inside. Use it anyway?"
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Use Anyway")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        setGameFolder(url)
    }

    func launchGame() {
        guard let base = gameFolder else { return }
        let app = base.appendingPathComponent("StarCraft II.app")
        guard FileManager.default.fileExists(atPath: app.path) else {
            append("ERROR: Could not find StarCraft II.app in \(base.path).")
            return
        }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error { self?.append("ERROR: Could not launch StarCraft II: \(error.localizedDescription)") }
                else { self?.append("Launching StarCraft II…") }
            }
        }
    }

    // MARK: Game running

    private func isGame(_ app: NSRunningApplication) -> Bool {
        if app.bundleIdentifier == "com.blizzard.starcraft2" { return true }
        guard let base = gameFolder?.path, let path = app.bundleURL?.path else { return false }
        // Anything launched from inside the game folder except the launcher and the editor.
        return path.hasPrefix(base + "/Versions") && !(app.localizedName ?? "").contains("Editor")
    }

    private func refreshRunning() {
        gameRunning = NSWorkspace.shared.runningApplications.contains(where: isGame)
    }

    private func watchGame() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshRunning() }
            })
        }
    }

    /// Runs `action` now, or after the user confirms if StarCraft II is running.
    private func unlessGameRunning(_ title: String, _ action: @escaping () -> Void) {
        refreshRunning()
        if gameRunning {
            confirmWhileRunning = PendingAction(title: title, run: action)
        } else {
            action()
        }
    }

    // MARK: Background work

    private func work<T>(_ job: @escaping (CampaignManager) -> T) async -> T? {
        guard let m = manager else {
            append("ERROR: Choose the StarCraft II folder first.")
            return nil
        }
        busy = true
        defer { busy = false; progressText = nil; progressValue = nil }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { cont.resume(returning: job(m)) }
        }
    }

    private func apply(_ scan: CampaignManager.ScanResult, _ actives: [Campaign: CampaignMod]) {
        mods = scan.mods
        active = actives
        for c in Campaign.playable {
            let list = scan.mods[c] ?? []
            if let sel = selection[c], list.contains(where: { $0.id == sel }) { continue }
            // Pre-select the installed mod, otherwise the first one available.
            selection[c] = actives[c].flatMap { a in list.first(where: { $0.sameInfo(as: a) })?.id } ?? list.first?.id
        }
        checkInstalls(scan, actives)
    }

    private static func snapshot(_ m: CampaignManager) -> (CampaignManager.ScanResult, [Campaign: CampaignMod]) {
        var actives: [Campaign: CampaignMod] = [:]
        for c in Campaign.playable { actives[c] = m.activeMod(for: c) }
        return (m.scanMods(), actives)
    }

    // MARK: Remembering what is installed

    /// What the app last installed for each campaign, per game folder, so it can tell when the
    /// files disappear.
    private var installedKey: String { "installed:" + (gameFolder?.path ?? "") }

    private func installedRecords() -> [String: [String: String]] {
        UserDefaults.standard.dictionary(forKey: installedKey) as? [String: [String: String]] ?? [:]
    }

    private func setRecord(_ mod: CampaignMod?, for c: Campaign) {
        var records = installedRecords()
        records[String(c.rawValue)] = mod.map { ["title": $0.title, "author": $0.author, "version": $0.version] }
        UserDefaults.standard.set(records, forKey: installedKey)
    }

    private func checkInstalls(_ scan: CampaignManager.ScanResult, _ actives: [Campaign: CampaignMod]) {
        let records = installedRecords()
        for c in Campaign.playable {
            let rec = records[String(c.rawValue)]
            if let a = actives[c] {
                if rec?["title"] != a.title || rec?["author"] != a.author || rec?["version"] != a.version { setRecord(a, for: c) }
                missing[c] = nil
            } else if let rec, let title = rec["title"] {
                let version = rec["version"] ?? "N/A"
                let mod = scan.mods[c]?.first { $0.title == title && $0.author == rec["author"] && $0.version == version }
                    ?? scan.mods[c]?.first { $0.title == title }
                missing[c] = MissingInstall(title: title, version: version, mod: mod)
            } else {
                missing[c] = nil
            }
        }
    }

    func forgetMissing(_ c: Campaign) {
        setRecord(nil, for: c)
        missing[c] = nil
    }

    // MARK: Actions

    func reload() {
        Task {
            guard let (scan, actives) = await work({ m -> (CampaignManager.ScanResult, [Campaign: CampaignMod]) in
                do { try m.prepare() } catch { m.log("ERROR: Could not create the campaign folders: \(error.localizedDescription)") }
                return Self.snapshot(m)
            }) else { return }
            apply(scan, actives)
            append("Loaded.")
            for (c, gone) in missing {
                append("WARNING: \(gone.title) was installed as \(c.title), but its files are gone (a game update or “Scan and Repair” may have removed them).")
            }
        }
    }

    func importItems(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            guard let (outcomes, scan, actives) = await work({ m -> ([CampaignManager.ImportOutcome], CampaignManager.ScanResult, [Campaign: CampaignMod]) in
                try? m.verifyDirectories()
                let outcomes = m.importItems(urls)
                let (s, a) = Self.snapshot(m)
                return (outcomes, s, a)
            }) else { return }
            apply(scan, actives)
            // Like the original: if exactly one campaign was imported, offer to activate it.
            guard outcomes.count == 1,
                  let mod = scan.mods.values.joined().first(where: { $0.topFolder.lastPathComponent == outcomes[0].name }),
                  mod.campaign != .none else { return }
            selection[mod.campaign] = mod.id
            if let old = outcomes[0].replaced {
                let wasInstalled = actives[mod.campaign].map { $0.sameInfo(as: old) } ?? false
                guard wasInstalled || actives[mod.campaign] == nil else { return }
                activateOffer = ActivateOffer(
                    mod: mod, title: "Campaign updated",
                    message: wasInstalled
                        ? "“\(mod.title)” was updated (\(old.version) → \(mod.version)). The installed copy is still the old version. Install the new one now?"
                        : "“\(mod.title)” was updated (\(old.version) → \(mod.version)). Make it the active \(mod.campaign.title) campaign?")
            } else {
                activateOffer = ActivateOffer(mod: mod, title: "Campaign imported",
                                              message: "Make “\(mod.title)” the active \(mod.campaign.title) campaign?")
            }
        }
    }

    func isActive(_ mod: CampaignMod) -> Bool {
        active[mod.campaign].map { $0.sameInfo(as: mod) } ?? false
    }

    func activateSelected(_ c: Campaign) {
        guard let id = selection[c], let mod = mods[c]?.first(where: { $0.id == id }) else { return }
        activate(mod)
    }

    func activate(_ mod: CampaignMod) {
        unlessGameRunning("Install “\(mod.title)” while StarCraft II is running?") { [weak self] in
            self?.performActivate(mod)
        }
    }

    private func performActivate(_ mod: CampaignMod) {
        Task {
            guard let (ok, scan, actives) = await work({ m -> (Bool, CampaignManager.ScanResult, [Campaign: CampaignMod]) in
                let ok = m.activate(mod)
                let (s, a) = Self.snapshot(m)
                return (ok, s, a)
            }) else { return }
            if ok { warnings.remove(mod.campaign); justActivated = mod } else { warnings.insert(mod.campaign) }
            apply(scan, actives)
        }
    }

    func restore(_ c: Campaign) {
        unlessGameRunning("Deactivate \(c.title) while StarCraft II is running?") { [weak self] in
            self?.performRestore(c)
        }
    }

    private func performRestore(_ c: Campaign) {
        Task {
            guard let (ok, scan, actives) = await work({ m -> (Bool, CampaignManager.ScanResult, [Campaign: CampaignMod]) in
                let ok = m.restore(c)
                let (s, a) = Self.snapshot(m)
                return (ok, s, a)
            }) else { return }
            if ok { warnings.remove(c); setRecord(nil, for: c) } else { warnings.insert(c) }
            if justActivated?.campaign == c { justActivated = nil }
            apply(scan, actives)
        }
    }

    func delete(_ mod: CampaignMod) {
        Task {
            guard let (scan, actives) = await work({ m -> (CampaignManager.ScanResult, [Campaign: CampaignMod]) in
                m.delete(mod)
                return Self.snapshot(m)
            }) else { return }
            selection[mod.campaign] = nil
            apply(scan, actives)
        }
    }

    func revealInFinder(_ sub: String) {
        guard let base = gameFolder else { return }
        let url = sub.isEmpty ? base : base.appendingPathComponent(sub)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// The standard About panel, crediting the original authors.
    func showAbout() {
        func link(_ text: String, _ url: String) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.link: URL(string: url)!])
        }
        let body: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor]
        let credits = NSMutableAttributedString()
        func text(_ t: String) { credits.append(NSAttributedString(string: t, attributes: body)) }
        text("Unofficial Mac port of the StarCraft II Custom Campaign Manager (SC2CCM).\n\n")
        text("Original program created by 7thAce and GiantGrantGames (MIT licence).\n")
        credits.append(link("github.com/7thace/SC2CCM", "https://github.com/7thace/SC2CCM"))
        text("\nThanks also to MajorKaza, a contributor to the original project, and to the CCM community on ")
        credits.append(link("Discord", "https://discord.gg/UCDyZyr6gg"))
        text(".")
        if !Self.updateRepo.isEmpty {
            text("\n\nMac port: ")
            credits.append(link("github.com/\(Self.updateRepo)", "https://github.com/\(Self.updateRepo)"))
        }
        text("\n\nNot affiliated with or endorsed by Blizzard Entertainment. StarCraft is a trademark of Blizzard Entertainment. No Blizzard artwork is used.")
        credits.addAttribute(.font, value: NSFont.systemFont(ofSize: 11), range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "SC2 Campaign Manager",
            .applicationVersion: Self.version,
            .version: "",
            .credits: credits,
        ])
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Copies the log, with the app and macOS versions, for bug reports.
    func copyLog() {
        let header = """
        SC2 Campaign Manager \(Self.version) (unofficial Mac port)
        \(ProcessInfo.processInfo.operatingSystemVersionString)
        Game folder: \(gameFolder?.path ?? "not set")
        Installed: \(Campaign.playable.map { "\($0.shortName)=\(active[$0].map { "\($0.title) \($0.version)" } ?? "original")" }.joined(separator: ", "))
        ---
        """
        let text = header + "\n" + log.map(\.text).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        append("Copied the log to the clipboard.")
    }

    // MARK: Updates

    /// Asks GitHub for the latest release. Automatic checks run at most once a day; no data is sent
    /// apart from the request itself.
    func checkForUpdates(manual: Bool) {
        if !manual && !autoUpdateCheck { return }
        guard !Self.updateRepo.isEmpty else {
            if manual { append("Update checks are not set up in this build (no GitHub repository configured).") }
            return
        }
        let defaults = UserDefaults.standard
        if !manual, let last = defaults.object(forKey: Self.lastUpdateCheckKey) as? Date, Date().timeIntervalSince(last) < 86_400 {
            return
        }
        guard let url = URL(string: "https://api.github.com/repos/\(Self.updateRepo)/releases?per_page=5") else { return }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SC2CampaignManager-Mac", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            struct Release: Decodable { let tag_name: String; let html_url: String; let draft: Bool? }
            // Newest published release first; pre-releases count, because this app is a beta.
            let release = data.flatMap { try? JSONDecoder().decode([Release].self, from: $0) }?
                .first { $0.draft != true }
            DispatchQueue.main.async {
                guard let self else { return }
                // Only ever open a page of our own repository.
                guard let release, let page = URL(string: release.html_url), page.scheme == "https",
                      page.host == "github.com", page.path.hasPrefix("/\(Self.updateRepo)/") else {
                    if manual { self.append("ERROR: Could not check for updates\(error.map { ": \($0.localizedDescription)" } ?? ".")") }
                    return
                }
                UserDefaults.standard.set(Date(), forKey: Self.lastUpdateCheckKey)
                let latest = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                if Version.isNewer(latest, than: Self.version) {
                    self.update = AvailableUpdate(version: latest, url: page)
                    self.append("Version \(latest) is available.")
                } else if manual {
                    self.append("You have the latest version (\(Self.version)).")
                }
            }
        }.resume()
    }
}
