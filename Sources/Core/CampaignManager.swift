// Core logic of the unofficial macOS port of the StarCraft II Custom Campaign Manager.
// Behaviour follows the original C# implementation (FormMain.cs / ZipService.cs) by 7thAce
// and GiantGrantGames. Foundation only, so it can be tested without the UI.

import Foundation

// MARK: - Campaign

enum Campaign: Int, CaseIterable, Identifiable {
    case none = 0, wol, hots, lotv, nco

    var id: Int { rawValue }

    static let playable: [Campaign] = [.wol, .hots, .lotv, .nco]

    var title: String {
        switch self {
        case .wol: return "Wings of Liberty"
        case .hots: return "Heart of the Swarm"
        case .lotv: return "Legacy of the Void"
        case .nco: return "Nova Covert Ops"
        case .none: return "Unknown"
        }
    }

    var shortName: String {
        switch self {
        case .wol: return "WoL"
        case .hots: return "HotS"
        case .lotv: return "LotV"
        case .nco: return "NCO"
        case .none: return "?"
        }
    }

    /// Sub-folder of `Maps/Campaign` that this campaign's files go into.
    var campaignSubpath: String {
        switch self {
        case .wol, .none: return ""
        case .hots: return "swarm"
        case .lotv: return "void"
        case .nco: return "nova"
        }
    }

    /// Same keyword matching as `Mod.SetCampaign` in the original.
    init(metadataValue raw: String) {
        let v = raw.lowercased()
        if v.contains("wings") || v.contains("liberty") || v.contains("wol") { self = .wol }
        else if v.contains("heart") || v.contains("swarm") || v.contains("hots") { self = .hots }
        else if v.contains("legacy") || v.contains("void") || v.contains("lotv") { self = .lotv }
        else if v.contains("nova") || v.contains("covert") || v.contains("ops") || v.contains("nco") { self = .nco }
        else { self = .none }
    }
}

// MARK: - Mod metadata

struct CampaignMod: Identifiable, Hashable {
    var title = "N/A"
    var author = "N/A"
    var description = "N/A"
    var version = "N/A"
    var campaign: Campaign = .none
    /// Folder that contains metadata.txt; its contents are what gets installed.
    var path: URL
    /// Top-level folder inside Maps/CustomCampaigns that holds this mod.
    var topFolder: URL
    /// Shown in the app; filled in by scanMods().
    var missionCount = 0
    var sizeBytes: Int64 = 0
    var readme: URL?

    var id: String { path.path }

    /// Same identity the original shows in its info boxes.
    func sameInfo(as other: CampaignMod) -> Bool {
        title == other.title && author == other.author && version == other.version
    }

    static func parse(metadataAt url: URL, topFolder: URL? = nil) -> CampaignMod {
        var mod = CampaignMod(path: url.deletingLastPathComponent(),
                              topFolder: topFolder ?? url.deletingLastPathComponent())
        for line in readText(url).components(separatedBy: .newlines) {
            // Original: line.Split('=', 2), key compared lower-case. We also trim whitespace.
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "title": mod.title = value
            case "desc": mod.description = value
            case "campaign": mod.campaign = Campaign(metadataValue: value)
            case "version": mod.version = value
            case "author": mod.author = value
            default: break
            }
        }
        return mod
    }

    private static func readText(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "" }
        var text: String
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            text = String(data: data, encoding: .utf16) ?? ""
        } else {
            text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        return text
    }
}

// MARK: - Errors

enum CCMError: LocalizedError {
    case unsafeZip(String)
    case unzipFailed(String)
    case notAZipOrFolder(String)
    case tooLarge(String)
    case tooManyFiles(String)

    var errorDescription: String? {
        switch self {
        case .unsafeZip(let n): return "\(n) contains paths that point outside its folder, so it was not extracted."
        case .unzipFailed(let n): return "Could not extract \(n)."
        case .notAZipOrFolder(let n): return "\(n) is not a .zip file or a folder."
        case .tooLarge(let n): return "\(n) is too large to import (over 4 GB unpacked), so it was not imported."
        case .tooManyFiles(let n): return "\(n) contains too many files, so it was not imported."
        }
    }
}

// MARK: - Manager

/// Not thread-safe by itself; the app only uses it from one background job at a time.
final class CampaignManager: @unchecked Sendable {
    let base: URL
    var log: (String) -> Void
    /// Progress of long operations: a short description and a fraction (nil = indeterminate).
    var progress: (String, Double?) -> Void = { _, _ in }
    var maxExtractedBytes: Int64 = 4_000_000_000
    var maxEntries = 20_000
    /// How things are removed from the library: the Trash by default (tests delete instead).
    var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    private let fm = FileManager.default

    /// Hidden file, next to a campaign's metadata.txt, listing the *.SC2Mod dependencies that came with it.
    /// It is copied along when the campaign is activated, so the installed copy lists its dependencies too.
    static let dependencyManifest = ".ccm-dependencies"
    /// Hidden folder inside CustomCampaigns where imports are unpacked before they are put in place.
    static let stagingName = ".ccm-staging"

    init(base: URL, log: @escaping (String) -> Void = { print($0) }) {
        self.base = base
        self.log = log
    }

    var mapsDir: URL { base.appendingPathComponent("Maps") }
    var customCampaignsDir: URL { mapsDir.appendingPathComponent("CustomCampaigns") }
    var campaignDir: URL { mapsDir.appendingPathComponent("Campaign") }
    var modsDir: URL { base.appendingPathComponent("Mods") }
    var voidPrologueDir: URL { campaignDir.appendingPathComponent("voidprologue") }
    /// Where a campaign is copied and checked before it replaces the installed one.
    private var installStagingDir: URL { mapsDir.appendingPathComponent(".ccm-install") }
    private var stagingDir: URL { customCampaignsDir.appendingPathComponent(Self.stagingName) }

    func targetDir(for c: Campaign) -> URL {
        c.campaignSubpath.isEmpty ? campaignDir : campaignDir.appendingPathComponent(c.campaignSubpath)
    }

    /// A folder looks like a StarCraft II install if it holds the game app or its data.
    static func looksLikeGameFolder(_ url: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: url.appendingPathComponent("StarCraft II.app").path)
            || fm.fileExists(atPath: url.appendingPathComponent("SC2Data").path)
            || fm.fileExists(atPath: url.appendingPathComponent("Versions").path)
    }

    // MARK: Setup

    /// verifyDirectories() in the original.
    func verifyDirectories() throws {
        for dir in [campaignDir, customCampaignsDir,
                    campaignDir.appendingPathComponent("swarm"),
                    campaignDir.appendingPathComponent("swarm/evolution"),
                    campaignDir.appendingPathComponent("void"),
                    voidPrologueDir,
                    campaignDir.appendingPathComponent("nova"),
                    modsDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// SC2MM_Load in the original: make folders, unpack zips, move dependencies.
    func prepare() throws {
        try verifyDirectories()
        try? fm.removeItem(at: stagingDir)   // left over from an interrupted import
        unzipPendingZips()
        handleDependencies()
    }

    // MARK: Import

    struct ImportOutcome: Equatable {
        /// Folder name inside Maps/CustomCampaigns.
        var name: String
        /// The older copy of the same campaign that this import replaced (moved to the Trash).
        var replaced: CampaignMod?
    }

    /// importFiles() in the original. Unlike the original, a dropped folder is copied (not moved),
    /// and importing a campaign that is already in the library replaces the old copy instead of
    /// mixing old and new files.
    @discardableResult
    func importItems(_ urls: [URL]) -> [ImportOutcome] {
        var outcomes: [ImportOutcome] = []
        var orphanCandidates = Set<String>()
        for url in urls {
            do {
                if let o = try importOne(url) {
                    outcomes.append(o)
                    if let old = o.replaced { orphanCandidates.formUnion(dependencies(in: old.path)) }
                }
            } catch {
                log("ERROR: \(error.localizedDescription)")
            }
        }
        try? fm.removeItem(at: stagingDir)
        unzipPendingZips()
        handleDependencies()
        removeUnusedDependencies(orphanCandidates)
        return outcomes
    }

    private func importOne(_ url: URL) throws -> ImportOutcome? {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
        let isZip = url.pathExtension.lowercased() == "zip"
        guard isZip || isDir.boolValue else { throw CCMError.notAZipOrFolder(url.lastPathComponent) }
        let name = isZip ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent

        // 1. Unpack or copy into a hidden staging folder.
        try? fm.removeItem(at: stagingDir)
        let staged = stagingDir.appendingPathComponent(name)
        try fm.createDirectory(at: staged, withIntermediateDirectories: true)
        if isZip {
            try extractZip(url, into: staged)
        } else {
            let total = directorySize(url)
            if total > maxExtractedBytes { throw CCMError.tooLarge(url.lastPathComponent) }
            var done: Int64 = 0
            progress("Copying \(name)", 0)
            try mergeCopy(from: url, to: staged) { bytes in
                done += bytes
                self.progress("Copying \(name)", total > 0 ? Double(done) / Double(total) : nil)
            }
        }
        // Never trust what the archive ships: links could point anywhere, and a dependency list
        // written by the author could name files to delete. Our own lists are made below.
        removeSymlinks(in: staged, source: url.lastPathComponent)
        removeShippedManifests(in: staged)
        moveLotVPrologue(in: staged, source: url.lastPathComponent)

        // 2. Is this campaign already in the library (same title and campaign)? Then it is an update.
        let incoming = shallowestMetadata(in: staged).map { CampaignMod.parse(metadataAt: $0, topFolder: staged) }
        let existing = scanMods(quiet: true).mods.values.joined().first { old in
            guard let new = incoming, new.title != "N/A" else { return false }
            return old.title == new.title && old.campaign == new.campaign
        }

        // 3. Put it in place.
        if let existing { try trash(existing.topFolder) }
        var final = customCampaignsDir.appendingPathComponent(name)
        var n = 2
        while fm.fileExists(atPath: final.path) {
            final = customCampaignsDir.appendingPathComponent("\(name) \(n)")
            n += 1
        }
        try fm.moveItem(at: staged, to: final)

        // 4. Start an (empty) dependency list; handleDependencies() fills it in.
        let modDir = shallowestMetadata(in: final)?.deletingLastPathComponent() ?? final
        let manifest = modDir.appendingPathComponent(Self.dependencyManifest)
        if !fm.fileExists(atPath: manifest.path) { try? Data().write(to: manifest) }

        if let existing, let incoming {
            let versions = existing.version == incoming.version ? "" : " (\(existing.version) → \(incoming.version))"
            log("Updated \(incoming.title)\(versions). The old copy was moved to the Trash.")
        } else {
            log(isZip ? "Unzipped \(final.lastPathComponent)." : "Copied folder \(final.lastPathComponent).")
        }
        return ImportOutcome(name: final.lastPathComponent, replaced: existing)
    }

    /// ZipService.unzipZips(): any .zip left in CustomCampaigns (e.g. dropped there in Finder)
    /// is imported, then deleted.
    func unzipPendingZips() {
        guard let items = try? fm.contentsOfDirectory(at: customCampaignsDir, includingPropertiesForKeys: nil) else { return }
        for zip in items where zip.pathExtension.lowercased() == "zip" {
            do {
                _ = try importOne(zip)
                try? fm.removeItem(at: zip)
            } catch {
                log("ERROR: \(error.localizedDescription)")
            }
        }
        try? fm.removeItem(at: stagingDir)
    }

    private func extractZip(_ zip: URL, into dest: URL) throws {
        // Zip-slip guard: refuse archives with absolute paths or ".." components.
        let listing = try run("/usr/bin/zipinfo", ["-1", zip.path])
        guard listing.status == 0 else { throw CCMError.unzipFailed(zip.lastPathComponent) }
        let entries = listing.output.split(separator: "\n")
        if entries.count > maxEntries { throw CCMError.tooManyFiles(zip.lastPathComponent) }
        for entry in entries {
            let parts = entry.split(whereSeparator: { $0 == "/" || $0 == "\\" })
            if entry.hasPrefix("/") || entry.hasPrefix("\\") || parts.contains("..") {
                throw CCMError.unsafeZip(zip.lastPathComponent)
            }
        }
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)

        // ditto gives no progress, so compare the size extracted so far with the archive's total.
        let total = (try? run("/usr/bin/zipinfo", ["-t", zip.path]))
            .flatMap { r in r.output.range(of: #"(\d+) bytes uncompressed"#, options: .regularExpression)
                .flatMap { Int64(r.output[$0].split(separator: " ")[0]) } } ?? 0
        if total > maxExtractedBytes { throw CCMError.tooLarge(zip.lastPathComponent) }
        let title = "Extracting \(zip.deletingPathExtension().lastPathComponent)"
        progress(title, total > 0 ? 0 : nil)
        var overflow = false
        let status = try run("/usr/bin/ditto", ["-x", "-k", zip.path, dest.path], whileRunning: {
            let size = self.directorySize(dest)
            if size > self.maxExtractedBytes { overflow = true; return true }   // the archive lied about its size
            if total > 0 { self.progress(title, min(1, Double(size) / Double(total))) }
            return false
        })
        if overflow { throw CCMError.tooLarge(zip.lastPathComponent) }
        guard status == 0 else { throw CCMError.unzipFailed(zip.lastPathComponent) }

        // Clean up macOS resource-fork folders. Symbolic links are removed by the caller.
        try? fm.removeItem(at: dest.appendingPathComponent("__MACOSX"))
    }

    /// Deletes every symbolic link inside `dir`; they could point at files outside the game folder.
    private func removeSymlinks(in dir: URL, source: String) {
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.isSymbolicLinkKey]) else { return }
        for case let item as URL in e {
            if (try? item.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                try? fm.removeItem(at: item)
                log("Removed symbolic link \(item.lastPathComponent) from \(source).")
            }
        }
    }

    private func removeShippedManifests(in dir: URL) {
        for f in findItems(in: dir, where: { $0.lastPathComponent == Self.dependencyManifest }, directoriesOnly: false) {
            try? fm.removeItem(at: f)
        }
    }

    /// ZipService: "lotvprologue" folders go to Maps/Campaign/voidprologue.
    private func moveLotVPrologue(in dir: URL, source: String) {
        for found in findItems(in: dir, where: { $0.lastPathComponent.lowercased() == "lotvprologue" }, directoriesOnly: true) {
            do {
                try verifyDirectories()
                _ = clearDir(voidPrologueDir)
                try mergeCopy(from: found, to: voidPrologueDir)
                try fm.removeItem(at: found)
                log("Moved the LotV prologue files from \(source) to Maps/Campaign/voidprologue.")
            } catch {
                log("ERROR: Could not move the LotV prologue files: \(error.localizedDescription)")
            }
        }
    }

    // MARK: Dependencies

    /// handleDependencies(): every *.SC2Mod (file or folder) under CustomCampaigns moves to Mods/,
    /// and is recorded in the dependency list of the campaign it came from.
    func handleDependencies() {
        let deps = findItems(in: customCampaignsDir, where: { $0.pathExtension.lowercased() == "sc2mod" }, directoriesOnly: false)
        for src in deps {
            let dest = modsDir.appendingPathComponent(src.lastPathComponent)
            let owner = campaignFolder(containing: src)
            do {
                try fm.createDirectory(at: modsDir, withIntermediateDirectories: true)
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.moveItem(at: src, to: dest)
                if let owner { record(dependency: src.lastPathComponent, in: owner) }
                log("Moved \(src.lastPathComponent) to the Mods (dependencies) folder.")
            } catch {
                log("ERROR: Could not move \(src.lastPathComponent) - quit StarCraft II and press Reload. (\(error.localizedDescription))")
            }
        }
    }

    /// The top-level folder in CustomCampaigns that `item` is inside.
    private func campaignFolder(containing item: URL) -> URL? {
        let rel = item.resolvingSymlinksInPath().pathComponents.dropFirst(customCampaignsDir.resolvingSymlinksInPath().pathComponents.count)
        guard let topName = rel.first, !topName.hasPrefix(".") else { return nil }
        return customCampaignsDir.appendingPathComponent(topName)
    }

    /// Adds `name` to the dependency list of a campaign folder.
    private func record(dependency name: String, in top: URL) {
        let modDir = shallowestMetadata(in: top)?.deletingLastPathComponent() ?? top
        var list = dependencies(in: modDir)
        guard !list.contains(name) else { return }
        list.insert(name)
        try? (list.sorted().joined(separator: "\n") + "\n")
            .write(to: modDir.appendingPathComponent(Self.dependencyManifest), atomically: true, encoding: .utf8)
    }

    /// The dependencies listed next to a campaign's metadata.txt (empty if there is no list).
    func dependencies(in modDir: URL) -> Set<String> {
        guard let text = try? String(contentsOf: modDir.appendingPathComponent(Self.dependencyManifest), encoding: .utf8)
        else { return [] }
        // Only plain *.SC2Mod names: no folders, no "..".
        return Set(text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter(Self.isPlainModName))
    }

    static func isPlainModName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.hasPrefix(".")
            && name.lowercased().hasSuffix(".sc2mod")
    }

    private func hasManifest(_ dir: URL) -> Bool {
        fm.fileExists(atPath: dir.appendingPathComponent(Self.dependencyManifest).path)
    }

    /// Moves to the Trash the dependencies among `candidates` that no campaign in the library and no
    /// installed campaign still lists. Does nothing if any campaign was imported before dependencies
    /// were tracked, because its needs are unknown.
    @discardableResult
    func removeUnusedDependencies(_ candidates: Set<String>) -> [String] {
        guard !candidates.isEmpty else { return [] }
        var inUse = Set<String>()
        var untracked: [String] = []
        for mod in scanMods(quiet: true).mods.values.joined() {
            if hasManifest(mod.path) { inUse.formUnion(dependencies(in: mod.path)) } else { untracked.append(mod.title) }
        }
        for c in Campaign.playable {
            let dir = targetDir(for: c)
            guard fm.fileExists(atPath: dir.appendingPathComponent("metadata.txt").path) else { continue }
            if hasManifest(dir) { inUse.formUnion(dependencies(in: dir)) } else { untracked.append("the installed \(c.title) campaign") }
        }
        let unused = candidates.subtracting(inUse).sorted()
        guard !unused.isEmpty else { return [] }
        guard untracked.isEmpty else {
            log("Kept \(unused.joined(separator: ", ")) in Mods: \(untracked.joined(separator: ", ")) was imported by an older version, so it is unknown which dependencies it needs. Import it again to fix this.")
            return []
        }
        var removed: [String] = []
        for name in unused {
            guard Self.isPlainModName(name) else { continue }
            let url = modsDir.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { continue }
            do {
                try trash(url)
                removed.append(name)
                log("Moved the unused dependency \(name) to the Trash.")
            } catch {
                log("ERROR: Could not remove \(name): \(error.localizedDescription)")
            }
        }
        return removed
    }

    // MARK: Listing

    struct ScanResult {
        var mods: [Campaign: [CampaignMod]] = [:]
    }

    /// populateModLists(): one mod per top-level folder in CustomCampaigns, found by its metadata.txt.
    func scanMods(quiet: Bool = false) -> ScanResult {
        var result = ScanResult()
        let say: (String) -> Void = quiet ? { _ in } : log
        guard let dirs = try? fm.contentsOfDirectory(at: customCampaignsDir, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsHiddenFiles]) else { return result }
        for dir in dirs.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
            guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let metas = metadataFiles(in: dir)
            guard let meta = metas.first else {
                say("FAILED TO LOAD: Unable to find metadata.txt for: \(dir.lastPathComponent)")
                continue
            }
            if metas.count > 1 {
                say("WARNING: Multiple metadata.txt found for: \(dir.lastPathComponent) (using the top-most one)")
            }
            var mod = CampaignMod.parse(metadataAt: meta, topFolder: dir)
            if !quiet { addDetails(to: &mod) }
            if mod.campaign == .none {
                say("WARNING: \(mod.title) does not say which campaign it is for (campaign= in metadata.txt).")
            }
            result.mods[mod.campaign, default: []].append(mod)
        }
        return result
    }

    /// Size, number of missions (*.SC2Map) and a readme, for the campaign list.
    private func addDetails(to mod: inout CampaignMod) {
        guard let e = fm.enumerator(at: mod.path, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isDirectoryKey]) else { return }
        for case let item as URL in e {
            let v = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isDirectoryKey])
            let ext = item.pathExtension.lowercased()
            if ext == "sc2map" { mod.missionCount += 1 }
            if v?.isRegularFile == true {
                mod.sizeBytes += Int64(v?.fileSize ?? 0)
                let name = item.deletingPathExtension().lastPathComponent.lowercased()
                if mod.readme == nil,
                   item.deletingLastPathComponent().resolvingSymlinksInPath().path == mod.path.resolvingSymlinksInPath().path,
                   name.hasPrefix("readme") || name.hasPrefix("read me"), ext == "txt" || ext == "md" {
                    mod.readme = item
                }
            }
        }
    }

    private func metadataFiles(in dir: URL) -> [URL] {
        findItems(in: dir, where: { $0.lastPathComponent.lowercased() == "metadata.txt" }, directoriesOnly: false)
            .sorted { $0.pathComponents.count < $1.pathComponents.count }
    }

    private func shallowestMetadata(in dir: URL) -> URL? { metadataFiles(in: dir).first }

    /// setInfoBoxes(): the mod currently installed for a campaign, or nil for Blizzard's default.
    func activeMod(for c: Campaign) -> CampaignMod? {
        let meta = targetDir(for: c).appendingPathComponent("metadata.txt")
        guard fm.fileExists(atPath: meta.path) else { return nil }
        return CampaignMod.parse(metadataAt: meta)
    }

    // MARK: Actions

    /// "Set to Active Campaign". The new files are copied and checked in a temporary folder first, so a
    /// failure leaves what is installed untouched. Returns false if anything went wrong.
    @discardableResult
    func activate(_ mod: CampaignMod) -> Bool {
        let c = mod.campaign
        guard c != .none else { log("ERROR: \(mod.title) has no campaign set."); return false }
        try? verifyDirectories()
        let target = targetDir(for: c)
        let previousDeps = dependencies(in: target)

        // 1. Copy to a staging folder next to Maps/Campaign and check the copy.
        try? fm.removeItem(at: installStagingDir)
        defer { try? fm.removeItem(at: installStagingDir) }
        do {
            let title = "Installing \(mod.title)"
            let total = directorySize(mod.path)
            var done: Int64 = 0
            progress(title, 0)
            try mergeCopy(from: mod.path, to: installStagingDir) { bytes in
                done += bytes
                self.progress(title, total > 0 ? Double(done) / Double(total) : nil)
            }
        } catch {
            log("ERROR: Could not copy \(mod.title): \(error.localizedDescription). Nothing was changed.")
            return false
        }
        let want = fileSummary(mod.path), got = fileSummary(installStagingDir)
        guard want == got else {
            log("ERROR: The copy of \(mod.title) is incomplete (\(got.count) of \(want.count) files). Nothing was changed.")
            return false
        }

        // 2. Clear what is there now, then move the verified copy in.
        guard clearCampaign(c) else {
            log("ERROR: Could not set \(c.title) - some files could not be removed. Quit StarCraft II and try again.")
            return false
        }
        do {
            for item in try fm.contentsOfDirectory(at: installStagingDir, includingPropertiesForKeys: nil) {
                let dest = target.appendingPathComponent(item.lastPathComponent)
                if fm.fileExists(atPath: dest.path) {
                    try mergeCopy(from: item, to: dest)
                } else {
                    try fm.moveItem(at: item, to: dest)
                }
            }
            try? verifyDirectories()
            log("Set \(c.title) to \(mod.title)" + (mod.title.last.map { "!.?".contains($0) } == true ? "" : "!"))
            removeUnusedDependencies(previousDeps)
            return true
        } catch {
            log("ERROR: Could not install \(mod.title): \(error.localizedDescription)")
            return false
        }
    }

    /// Number of files and their total size, ignoring what mergeCopy skips.
    private func fileSummary(_ dir: URL) -> (count: Int, bytes: Int64) {
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return (0, 0) }
        var count = 0, bytes: Int64 = 0
        for case let item as URL in e where item.lastPathComponent != ".DS_Store" {
            let v = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { count += 1; bytes += Int64(v?.fileSize ?? 0) }
        }
        return (count, bytes)
    }

    /// "Restore to Unmodified" (shown as Deactivate).
    @discardableResult
    func restore(_ c: Campaign) -> Bool {
        log("Resetting \(c.title) to default.")
        let previousDeps = dependencies(in: targetDir(for: c))
        let ok = clearCampaign(c)
        try? verifyDirectories()
        log(ok ? "Clear complete!" : "ERROR: Could not reset \(c.title) - some files could not be removed.")
        if ok { removeUnusedDependencies(previousDeps) }
        return ok
    }

    /// "Delete Mod Files": moves the mod's folder to the Trash (the original deleted it outright),
    /// along with the dependencies that nothing else needs.
    @discardableResult
    func delete(_ mod: CampaignMod) -> Bool {
        let deps = dependencies(in: mod.path)
        do {
            try trash(mod.topFolder)
            log("Moved \(mod.title) to the Trash.")
        } catch {
            log("ERROR: Could not delete \(mod.title): \(error.localizedDescription)")
            return false
        }
        removeUnusedDependencies(deps)
        return true
    }

    /// Empties the folder a campaign's files live in. Wings of Liberty lives at the root of
    /// Maps/Campaign, so the other campaigns' folders are kept.
    private func clearCampaign(_ c: Campaign) -> Bool {
        let target = targetDir(for: c)
        // A campaign installed by this app has a metadata.txt and a copy in the library, so it can be deleted.
        // Anything else in the folder is the user's own: send it to the Trash instead of deleting it.
        let managed = fm.fileExists(atPath: target.appendingPathComponent("metadata.txt").path)
        switch c {
        case .wol: return clearDir(campaignDir, keeping: ["swarm", "void", "voidprologue", "nova"], useTrash: !managed)
        default: return clearDir(target, useTrash: !managed)
        }
    }

    // MARK: File helpers

    /// clearDir(): deletes everything inside `dir` except the named sub-folders.
    func clearDir(_ dir: URL, keeping keep: Set<String> = [], useTrash: Bool = false) -> Bool {
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return true }
        var ok = true
        for item in items where !keep.contains(item.lastPathComponent.lowercased()) {
            if item.lastPathComponent == ".DS_Store" { try? fm.removeItem(at: item); continue }
            do {
                if useTrash {
                    try trash(item)
                    log("Moved \(item.lastPathComponent), which was already in the campaign folder, to the Trash.")
                } else {
                    try fm.removeItem(at: item)
                }
            } catch {
                log("ERROR: Could not delete campaign file \(item.lastPathComponent).")
                ok = false
            }
        }
        return ok
    }

    /// copyFilesAndFolders(): copies the contents of `src` into `dst`, replacing files of the same name.
    /// `copied` is called with the size of each file once it is copied.
    func mergeCopy(from src: URL, to dst: URL, copied: ((Int64) -> Void)? = nil) throws {
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey]) {
            if item.lastPathComponent == ".DS_Store" { continue }
            let target = dst.appendingPathComponent(item.lastPathComponent)
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }   // never copy links
            if values?.isDirectory == true {
                var targetIsDir: ObjCBool = false
                if fm.fileExists(atPath: target.path, isDirectory: &targetIsDir), !targetIsDir.boolValue {
                    try fm.removeItem(at: target)
                }
                try mergeCopy(from: item, to: target, copied: copied)
            } else {
                if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
                try fm.copyItem(at: item, to: target)
                copied?(Int64(values?.fileSize ?? 0))
            }
        }
    }

    /// Total size of the files inside a folder.
    func directorySize(_ dir: URL) -> Int64 {
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in e {
            let v = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { total += Int64(v?.fileSize ?? 0) }
        }
        return total
    }

    /// Recursive search that does not descend into matched folders or into __MACOSX.
    private func findItems(in root: URL, where match: (URL) -> Bool, directoriesOnly: Bool) -> [URL] {
        guard let e = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
        var found: [URL] = []
        for case let item as URL in e {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if isDir && (item.lastPathComponent == "__MACOSX" || item.lastPathComponent == Self.stagingName) {
                e.skipDescendants(); continue
            }
            if match(item) && (!directoriesOnly || isDir) {
                found.append(item)
                if isDir { e.skipDescendants() }
            }
        }
        return found
    }

    private func run(_ tool: String, _ args: [String]) throws -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Runs a tool with no output, calling `tick` about three times a second until it exits.
    /// If `tick` returns true the tool is stopped.
    private func run(_ tool: String, _ args: [String], whileRunning tick: () -> Bool) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        while p.isRunning {
            Thread.sleep(forTimeInterval: 0.3)
            if tick() { p.terminate(); break }
        }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
