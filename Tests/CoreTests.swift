// Run with ./test.sh — exercises CampaignManager against a throw-away fake StarCraft II folder.
import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String, line: Int = #line) {
    print(cond ? "  ok   \(msg)" : "  FAIL \(msg) (line \(line))")
    if !cond { failures += 1 }
}

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("ccm-test-\(UUID().uuidString)")
let game = root.appendingPathComponent("StarCraft II")
let src = root.appendingPathComponent("src")
try! fm.createDirectory(at: game.appendingPathComponent("StarCraft II.app"), withIntermediateDirectories: true)
try! fm.createDirectory(at: src, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }

func write(_ path: String, _ text: String, in base: URL = src) {
    let url = base.appendingPathComponent(path)
    try! fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! text.write(to: url, atomically: true, encoding: .utf8)
}
func zip(_ folder: String, _ name: String) -> URL {
    let out = root.appendingPathComponent(name)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
    p.currentDirectoryURL = src.appendingPathComponent(folder)
    p.arguments = ["-qr", out.path, "."]
    try! p.run(); p.waitUntilExit()
    return out
}
func exists(_ rel: String) -> Bool { fm.fileExists(atPath: game.appendingPathComponent(rel).path) }

var logs: [String] = []
let m = CampaignManager(base: game, log: { logs.append($0) })
m.trash = { try fm.removeItem(at: $0) }   // keep the real Trash clean
var progressCalls = 0
m.progress = { _, _ in progressCalls += 1 }

print("Setup")
check(CampaignManager.looksLikeGameFolder(game), "fake folder detected as a game folder")
try! m.prepare()
for d in ["Maps/Campaign/swarm/evolution", "Maps/Campaign/void", "Maps/Campaign/voidprologue",
          "Maps/Campaign/nova", "Maps/CustomCampaigns", "Mods"] {
    check(exists(d), "created \(d)")
}

print("Metadata parsing")
write("meta/metadata.txt", "\u{FEFF}title=Test Mod\r\nauthor = Someone\r\ncampaign=Heart of the Swarm\r\nversion=1.2\r\ndesc=Line with = sign\r\n")
let parsed = CampaignMod.parse(metadataAt: src.appendingPathComponent("meta/metadata.txt"))
check(parsed.title == "Test Mod", "title (BOM + CRLF)")
check(parsed.author == "Someone", "author with spaces around =")
check(parsed.campaign == .hots, "campaign keyword match")
check(parsed.description == "Line with = sign", "value containing =")
check(Campaign(metadataValue: "Covert Ops") == .nco && Campaign(metadataValue: "LotV") == .lotv
      && Campaign(metadataValue: "wol") == .wol && Campaign(metadataValue: "xyz") == .none, "campaign names")

print("Import zip (WoL, nested folder, dependency)")
write("wolmod/Inner/metadata.txt", "title=Liberty Plus\nauthor=A\ncampaign=wol\nversion=2\n")
write("wolmod/Inner/mission01.SC2Map", "map1")
write("wolmod/Inner/sub/asset.txt", "asset")
write("wolmod/Deps/LibertyPlus.SC2Mod/data.txt", "dep")
let wolZip = zip("wolmod", "Liberty Plus.zip")
let imported = m.importItems([wolZip])
check(imported.map(\.name) == ["Liberty Plus"] && imported[0].replaced == nil, "import returns folder name")
check(progressCalls > 0, "progress reported")
check(exists("Mods/LibertyPlus.SC2Mod/data.txt"), "SC2Mod folder moved to Mods")
check(!exists("Maps/CustomCampaigns/Liberty Plus/Deps/LibertyPlus.SC2Mod"), "SC2Mod removed from campaign folder")
check(fm.fileExists(atPath: wolZip.path), "source zip left in place")

print("Import folder (HotS) and zip (LotV with prologue)")
write("hots/metadata.txt", "title=Swarm Plus\ncampaign=hots\n")
write("hots/m1.SC2Map", "h1")
write("hots/evolution/evo.SC2Map", "evo")
m.importItems([src.appendingPathComponent("hots")])
check(fm.fileExists(atPath: src.appendingPathComponent("hots/m1.SC2Map").path), "source folder kept")
write("lotv/metadata.txt", "title=Void Plus\ncampaign=Legacy of the Void\n")
write("lotv/v1.SC2Map", "v1")
write("lotv/lotvprologue/p1.SC2Map", "p1")
m.importItems([zip("lotv", "Void Plus.zip")])
check(exists("Maps/Campaign/voidprologue/p1.SC2Map"), "lotvprologue moved to voidprologue")

print("Scan")
write("broken/readme.txt", "no metadata")
m.importItems([src.appendingPathComponent("broken")])
let scan = m.scanMods()
check(scan.mods[.wol]?.map(\.title) == ["Liberty Plus"], "WoL list")
check(scan.mods[.hots]?.map(\.title) == ["Swarm Plus"], "HotS list")
check(scan.mods[.lotv]?.map(\.title) == ["Void Plus"], "LotV list")
check(logs.contains { $0.contains("FAILED TO LOAD") && $0.contains("broken") }, "folder without metadata reported")

print("Activate")
let wol = scan.mods[.wol]![0], hots = scan.mods[.hots]![0], lotv = scan.mods[.lotv]![0]
check(m.activate(hots), "activate HotS")
check(exists("Maps/Campaign/swarm/m1.SC2Map") && exists("Maps/Campaign/swarm/evolution/evo.SC2Map"), "HotS files + evolution installed")
check(m.activate(lotv), "activate LotV")
check(m.activate(wol), "activate WoL")
check(exists("Maps/Campaign/mission01.SC2Map") && exists("Maps/Campaign/sub/asset.txt"), "WoL files at Campaign root")
check(exists("Maps/Campaign/swarm/m1.SC2Map") && exists("Maps/Campaign/void/v1.SC2Map")
      && exists("Maps/Campaign/voidprologue/p1.SC2Map"), "activating WoL keeps other campaigns")
check(m.activeMod(for: .wol)?.title == "Liberty Plus", "active WoL detected")
check(m.activeMod(for: .nco) == nil, "NCO still default")

print("Switch HotS to another mod replaces old files")
write("hots2/metadata.txt", "title=Swarm Two\ncampaign=swarm\n")
write("hots2/other.SC2Map", "o")
m.importItems([src.appendingPathComponent("hots2")])
let hots2 = m.scanMods().mods[.hots]!.first { $0.title == "Swarm Two" }!
check(m.activate(hots2), "activate second HotS mod")
check(!exists("Maps/Campaign/swarm/m1.SC2Map") && !exists("Maps/Campaign/swarm/evolution/evo.SC2Map"), "old HotS files gone")
check(exists("Maps/Campaign/swarm/evolution"), "evolution folder recreated")

print("Restore")
check(m.restore(.wol), "restore WoL")
check(!exists("Maps/Campaign/mission01.SC2Map") && !exists("Maps/Campaign/metadata.txt") && !exists("Maps/Campaign/sub"), "WoL files removed")
check(exists("Maps/Campaign/swarm/other.SC2Map") && exists("Maps/Campaign/void/v1.SC2Map"), "other campaigns untouched")
check(m.restore(.hots), "restore HotS")
check(m.activeMod(for: .hots) == nil, "HotS back to default")

print("Dependency lists")
let lp = m.scanMods().mods[.wol]![0]
check(m.dependencies(in: lp.path) == ["LibertyPlus.SC2Mod"], "dependency recorded next to metadata.txt")
check(exists("Maps/CustomCampaigns/hots/.ccm-dependencies"), "empty list written for a campaign without dependencies")
check(m.activate(lp) && exists("Maps/Campaign/.ccm-dependencies"), "list copied with the installed campaign")
check(m.restore(.wol) && exists("Mods/LibertyPlus.SC2Mod"), "deactivating keeps dependencies the library still needs")

print("Importing a new version replaces the old one")
try! fm.removeItem(at: src.appendingPathComponent("wolmod/Inner/mission01.SC2Map"))
write("wolmod/Inner/mission02.SC2Map", "map2")
write("wolmod/Inner/metadata.txt", "title=Liberty Plus\nauthor=A\ncampaign=wol\nversion=3\n")
let upd = m.importItems([zip("wolmod", "Liberty Plus v3.zip")])
check(upd.first?.replaced?.version == "2", "outcome names the replaced version")
let wols = m.scanMods().mods[.wol] ?? []
check(wols.count == 1 && wols[0].version == "3", "one copy left, the new version")
check(!exists("Maps/CustomCampaigns/Liberty Plus") && exists("Maps/CustomCampaigns/Liberty Plus v3/Inner/mission02.SC2Map"), "old folder removed")
check(exists("Mods/LibertyPlus.SC2Mod/data.txt"), "shared dependency still there")

print("Same folder name, different campaign")
write("Liberty Plus v3/metadata.txt", "title=Something Else\ncampaign=nco\n")
let clash = m.importItems([src.appendingPathComponent("Liberty Plus v3")])
check(clash.first?.name == "Liberty Plus v3 2" && clash.first?.replaced == nil, "imported under a new name")
check(m.scanMods().mods[.wol]?.count == 1, "existing campaign untouched")

print("Deleting removes dependencies nothing else uses")
write("other/metadata.txt", "title=Other Lib\ncampaign=wol\n")
write("other/LibertyPlus.SC2Mod/data.txt", "dep2")
write("other/Own.SC2Mod", "own")
func importOther() -> CampaignMod {
    m.importItems([src.appendingPathComponent("other")])
    return m.scanMods().mods[.wol]!.first { $0.title == "Other Lib" }!
}
var other = importOther()
check(m.dependencies(in: other.path) == ["LibertyPlus.SC2Mod", "Own.SC2Mod"], "both dependencies recorded")
check(m.delete(other), "delete")
check(!exists("Mods/Own.SC2Mod"), "unused dependency removed")
check(exists("Mods/LibertyPlus.SC2Mod"), "dependency shared with another campaign kept")

print("An installed campaign keeps its dependencies until deactivated")
other = importOther()
check(m.activate(other), "activate")
m.delete(other)
check(exists("Mods/Own.SC2Mod"), "kept while installed")
m.restore(.wol)
check(!exists("Mods/Own.SC2Mod"), "removed after deactivating")

print("Campaigns imported by an older version block removal")
write("Maps/CustomCampaigns/Legacy/metadata.txt", "title=Legacy\ncampaign=nco\n", in: game)
other = importOther()
m.delete(other)
check(exists("Mods/Own.SC2Mod"), "kept when another campaign has no dependency list")
check(logs.contains { $0.contains("imported by an older version") }, "explained in the log")

print("Attacks: hostile campaigns must not reach outside the game folder")
let game2 = root.appendingPathComponent("game2/StarCraft II")
try! fm.createDirectory(at: game2.appendingPathComponent("StarCraft II.app"), withIntermediateDirectories: true)
let m2 = CampaignManager(base: game2, log: { logs.append($0) })
m2.trash = { try fm.removeItem(at: $0) }
try! m2.prepare()
let victimDir = root.appendingPathComponent("game2/victim")
func resetVictim() { write("important.txt", "keep me", in: victimDir) }
resetVictim()
func pyzip(_ out: URL, _ body: String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    p.arguments = ["-I", "-c", "import zipfile,sys\nz=zipfile.ZipFile(sys.argv[1],'w')\n" + body + "\nz.close()", out.path]
    try! p.run(); p.waitUntilExit()
}
func victimIntact() -> Bool { (try? String(contentsOf: victimDir.appendingPathComponent("important.txt"))) == "keep me" }
func mod2(_ title: String) -> CampaignMod? { m2.scanMods(quiet: true).mods.values.joined().first { $0.title == title } }

// 1. A dependency list shipped inside the zip tries to point outside Mods.
let evilDeps = root.appendingPathComponent("evildeps.zip")
pyzip(evilDeps, "z.writestr('metadata.txt','title=EvilDeps\\ncampaign=wol')\nz.writestr('.ccm-dependencies','../../victim\\n../Maps\\n/etc\\nGood.SC2Mod\\n')\nz.writestr('Good.SC2Mod/x.txt','x')")
m2.importItems([evilDeps])
if let evil = mod2("EvilDeps") { m2.delete(evil) }
check(victimIntact(), "path in a shipped dependency list cannot trash outside files")
check(fm.fileExists(atPath: game2.appendingPathComponent("Maps").path), "path to ../Maps ignored")

resetVictim()
// 2. A symlink in a zip followed by a file written through it.
let outside = root.appendingPathComponent("game2/outside")
try! fm.createDirectory(at: outside, withIntermediateDirectories: true)
let linkZip = root.appendingPathComponent("link.zip")
pyzip(linkZip, "i=zipfile.ZipInfo('portal')\ni.external_attr=(0o120777<<16)\nz.writestr(i,sys.argv[1][:-9]+'outside')\nz.writestr('portal/pwned.txt','pwned')\nz.writestr('metadata.txt','title=Link\\ncampaign=wol')")
m2.importItems([linkZip])
check(!fm.fileExists(atPath: outside.appendingPathComponent("pwned.txt").path), "file cannot be written through a zip symlink")

// 3. A folder containing a symlink is imported without the link.
let linkSrc = root.appendingPathComponent("linkfolder")
try! fm.createDirectory(at: linkSrc, withIntermediateDirectories: true)
write("metadata.txt", "title=LinkFolder\ncampaign=wol", in: linkSrc)
try! fm.createSymbolicLink(at: linkSrc.appendingPathComponent("portal"), withDestinationURL: victimDir)
m2.importItems([linkSrc])
let libLink = mod2("LinkFolder")?.path.appendingPathComponent("portal")
check(libLink == nil || (try? fm.destinationOfSymbolicLink(atPath: libLink!.path)) == nil, "symlink in a dropped folder is not imported")
if let lf = mod2("LinkFolder") { m2.activate(lf); m2.restore(.wol) }
check(victimIntact(), "activating and deactivating never touches what a link pointed to")

// 4. Zip bombs: size and file-count limits.
m2.maxExtractedBytes = 1_000
let bomb = root.appendingPathComponent("bomb.zip")
pyzip(bomb, "z.writestr('metadata.txt','title=Bomb\\ncampaign=wol')\nz.writestr('big.bin','0'*50000)")
m2.importItems([bomb])
check(mod2("Bomb") == nil && logs.contains { $0.contains("too large") }, "oversized archive refused")
m2.maxExtractedBytes = 4_000_000_000
m2.maxEntries = 5
let many = root.appendingPathComponent("many.zip")
pyzip(many, "z.writestr('metadata.txt','title=Many\\ncampaign=wol')\nfor n in range(20): z.writestr('f%d.txt'%n,'x')")
m2.importItems([many])
check(mod2("Many") == nil && logs.contains { $0.contains("too many files") }, "archive with too many files refused")
m2.maxEntries = 20_000

// 5. Odd folder names.
write("odd/metadata.txt", "title=Odd\ncampaign=wol")
let oddOut = m2.importItems([src.appendingPathComponent("odd")])
check(oddOut.first.map { !$0.name.contains("/") && !$0.name.hasPrefix(".") } ?? false, "imported folder name is a plain visible name")

print("Safe install: failures change nothing, your own files go to the Trash")
let game3 = root.appendingPathComponent("game3/StarCraft II")
try! fm.createDirectory(at: game3.appendingPathComponent("StarCraft II.app"), withIntermediateDirectories: true)
let m3 = CampaignManager(base: game3, log: { logs.append($0) })
var trashed: [String] = []
m3.trash = { trashed.append($0.lastPathComponent); try fm.removeItem(at: $0) }
try! m3.prepare()
write("Maps/Campaign/mine.txt", "my own file", in: game3)
write("a/metadata.txt", "title=Alpha\ncampaign=wol\nversion=1")
write("a/a1.SC2Map", "alpha")
write("b/metadata.txt", "title=Beta\ncampaign=wol\nversion=1")
write("b/b1.SC2Map", "beta")
write("b/b2.SC2Map", "beta2")
m3.importItems([src.appendingPathComponent("a"), src.appendingPathComponent("b")])
func mod3(_ t: String) -> CampaignMod { m3.scanMods(quiet: true).mods.values.joined().first { $0.title == t }! }
check(m3.activate(mod3("Alpha")), "install Alpha")
check(trashed == ["mine.txt"], "the user's own file was sent to the Trash, not deleted")
trashed = []
check(m3.activate(mod3("Beta")), "switch to Beta")
check(trashed.isEmpty, "replacing an installed campaign does not fill the Trash")
check(fm.fileExists(atPath: game3.appendingPathComponent("Maps/Campaign/b2.SC2Map").path)
      && !fm.fileExists(atPath: game3.appendingPathComponent("Maps/Campaign/a1.SC2Map").path), "Beta installed, Alpha gone")
// A file that cannot be read makes the copy fail: Beta must stay installed.
let alphaFile = mod3("Alpha").path.appendingPathComponent("a1.SC2Map")
chmod(alphaFile.path, 0)
let failed = !m3.activate(mod3("Alpha"))
chmod(alphaFile.path, 0o644)
check(failed, "installing an unreadable campaign fails")
check(m3.activeMod(for: .wol)?.title == "Beta" && fm.fileExists(atPath: game3.appendingPathComponent("Maps/Campaign/b2.SC2Map").path),
      "the installed campaign is untouched after a failed install")
check(!fm.fileExists(atPath: game3.appendingPathComponent("Maps/.ccm-install").path), "no temporary folder left behind")

print("Campaign details")
write("det/metadata.txt", "title=Details\ncampaign=wol")
write("det/m1.SC2Map", "12345")
write("det/sub/m2.SC2Map", "12345")
write("det/README.txt", "hello")
m3.importItems([src.appendingPathComponent("det")])
let det = m3.scanMods().mods[.wol]!.first { $0.title == "Details" }!
check(det.missionCount == 2 && det.sizeBytes >= 25 && det.readme?.lastPathComponent == "README.txt", "mission count, size and readme found")

print("Versions")
check(Version.isNewer("1.2.1", than: "1.2.0") && !Version.isNewer("1.2.0", than: "1.2.0") && !Version.isNewer("1.1.9", than: "1.2.0"), "plain versions")
check(Version.isNewer("1.2.1-beta.1", than: "1.2.0"), "a beta of the next version is newer than the current release")
check(!Version.isNewer("1.2.1-beta.1", than: "1.2.1") && Version.isNewer("1.2.1", than: "1.2.1-beta.2"), "a final release beats its betas")
check(Version.isNewer("1.2.1-beta.2", than: "1.2.1-beta.1") && Version.isNewer("1.2.1-beta.1", than: "1.2.1-alpha.3"), "beta numbering and alpha < beta")
check(Version.isNewer("v1.10.0", than: "1.9.0"), "numeric, not alphabetical")
check(Version.channel("1.2.1-beta.1") == "beta" && Version.channel("1.2.1-alpha") == "alpha" && Version.channel("1.2.1") == nil, "channel names")

print("Unsafe zip is refused")
let evil = root.appendingPathComponent("evil.zip")
let py = Process()
py.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
py.arguments = ["-I", "-c", "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.writestr('../../escape.txt','x'); z.writestr('metadata.txt','title=Evil'); z.close()", evil.path]
try! py.run(); py.waitUntilExit()
m.importItems([evil])
check(!fm.fileExists(atPath: game.appendingPathComponent("Maps/escape.txt").path)
      && !fm.fileExists(atPath: game.appendingPathComponent("escape.txt").path), "no file written outside")
check(logs.contains { $0.contains("evil.zip contains paths") }, "unsafe zip reported")

print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
print("--- log ---"); logs.forEach { print("  " + $0) }
exit(failures == 0 ? 0 : 1)
