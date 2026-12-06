// Views for the unofficial macOS port of the StarCraft II Custom Campaign Manager.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    private let columns = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 14) {
                HeaderBar()
                FolderBar()
                ScrollView {
                    VStack(spacing: 18) {
                        if let update = model.update { UpdateBanner(update: update) }
                        if model.gameRunning { RunningBanner() }
                        ForEach(Campaign.playable.filter { model.missing[$0] != nil }) { c in
                            MissingBanner(campaign: c, gone: model.missing[c]!)
                        }
                        if let mod = model.justActivated {
                            ReadyBanner(mod: mod)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        } else if !model.hasAnyMods {
                            EmptyHint()
                        }
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(Campaign.playable) { CampaignPanel(campaign: $0) }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                    .animation(.easeInOut(duration: 0.25), value: model.justActivated?.id)
                }
                ConsolePanel()
                Footer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 34)
            .padding(.bottom, 14)
            .disabled(model.busy)
            dropOverlay
        }
        .foregroundStyle(Theme.text)
        .onDrop(of: [.fileURL], isTargeted: $model.dropTargeted, perform: handleDrop)
        .fileImporter(isPresented: $model.showImporter, allowedContentTypes: [.zip, .folder],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { model.importItems(urls) }
        }
        .alert(model.activateOffer?.title ?? "",
               isPresented: Binding(get: { model.activateOffer != nil }, set: { if !$0 { model.activateOffer = nil } }),
               presenting: model.activateOffer) { offer in
            Button("Activate Now") { model.activate(offer.mod) }
            Button("Later", role: .cancel) {}
        } message: { offer in
            Text(offer.message)
        }
        .alert(model.confirmWhileRunning?.title ?? "",
               isPresented: Binding(get: { model.confirmWhileRunning != nil }, set: { if !$0 { model.confirmWhileRunning = nil } }),
               presenting: model.confirmWhileRunning) { action in
            Button("I’m in the Main Menu") { action.run() }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("StarCraft II is open. Changing campaign files during a mission can crash the game or break your save. Only continue if the game is at its main menu (quitting it is safest).")
        }
        .alert("Delete campaign?",
               isPresented: Binding(get: { model.askDelete != nil }, set: { if !$0 { model.askDelete = nil } }),
               presenting: model.askDelete) { mod in
            Button("Move to Trash", role: .destructive) { model.delete(mod) }
            Button("Cancel", role: .cancel) {}
        } message: { mod in
            Text("“\(mod.title)” will be moved to the Trash, with the dependency files (in Mods) that no other campaign uses. If it is the active campaign, it stays installed until you deactivate it or activate another one.")
        }
        .sheet(isPresented: $model.showHelp, onDismiss: model.helpClosed) {
            HelpSheet()
        }
    }

    @ViewBuilder private var dropOverlay: some View {
        if model.dropTargeted {
            ZStack {
                Color.black.opacity(0.55)
                VStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 44, weight: .light))
                    Text("DROP TO IMPORT").font(Theme.display(24, .heavy)).tracking(4)
                    Text("Campaign .zip files or folders").font(.callout).foregroundStyle(Theme.dim)
                }
                .foregroundStyle(Theme.cyan)
                .padding(48)
                .holoPanel(Theme.cyan, cut: 22, glow: 0.6)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { model.importItems(urls) }
        return true
    }
}

// MARK: - Header

struct HeaderBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Emblem()
            VStack(alignment: .leading, spacing: 3) {
                Text("CUSTOM CAMPAIGN MANAGER")
                    .font(Theme.display(18, .heavy))
                    .tracking(2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(LinearGradient(colors: [.white, Theme.cyan], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.cyan.opacity(0.5), radius: 8)
                HStack(spacing: 8) {
                    TacticalLabel("Unofficial Mac port").lineLimit(1)
                    if let channel = AppModel.channel { ChannelBadge(channel: channel) }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if model.busy { BusyIndicator() }
            Button { model.showHelp = true } label: { Image(systemName: "questionmark") }
                .buttonStyle(SC2Button())
                .help("How it works")
                .accessibilityLabel("How it works")
            Button { model.reload() } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(SC2Button())
                .help("Reload campaigns")
                .accessibilityLabel("Reload campaigns")
            Button { model.showImporter = true } label: { Label("Import", systemImage: "plus") }
                .buttonStyle(SC2Button())
            Button { model.launchGame() } label: { Label("Launch StarCraft II", systemImage: "play.fill") }
                .buttonStyle(SC2Button(kind: .primary, accent: Theme.go))
                .disabled(model.gameFolder == nil)
        }
    }
}

/// A simple geometric badge (hexagon + chevrons) drawn in code.
struct Emblem: View {
    var body: some View {
        ZStack {
            Hexagon().fill(LinearGradient(colors: [Theme.cyan.opacity(0.35), Theme.cyan.opacity(0.05)],
                                          startPoint: .top, endPoint: .bottom))
            Hexagon().stroke(Theme.cyan, lineWidth: 1.5)
            Image(systemName: "chevron.up.2")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(Theme.cyan)
        }
        .frame(width: 46, height: 50)
        .shadow(color: Theme.cyan.opacity(0.6), radius: 10)
    }
}

struct Hexagon: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + w, y: r.minY + h * 0.25))
        p.addLine(to: CGPoint(x: r.minX + w, y: r.minY + h * 0.75))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.75))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.25))
        p.closeSubpath()
        return p
    }
}

struct FolderBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(model.gameFolder == nil ? Theme.danger : Theme.go)
                .frame(width: 7, height: 7)
                .shadow(color: model.gameFolder == nil ? Theme.danger : Theme.go, radius: 4)
            TacticalLabel(model.gameFolder == nil ? "Game not found" : "Game linked")
            Text(model.gameFolder?.path ?? "Choose your StarCraft II folder")
                .font(Theme.mono(11))
                .foregroundStyle(Theme.dim)
                .lineLimit(1).truncationMode(.middle)
                .textSelection(.enabled)
            Spacer()
            Button("Open Campaigns Folder") { model.revealInFinder("Maps/CustomCampaigns") }
                .buttonStyle(.link)
                .disabled(model.gameFolder == nil)
            Button("Change…") { model.chooseGameFolder() }
                .buttonStyle(.link)
        }
        .font(.caption)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Chamfer(cut: 8).fill(Color.white.opacity(0.03)))
        .overlay(Chamfer(cut: 8).stroke(Theme.faint.opacity(0.6), lineWidth: 1))
    }
}

// MARK: - Banners

struct ReadyBanner: View {
    @EnvironmentObject var model: AppModel
    let mod: CampaignMod

    var body: some View {
        let accent = mod.campaign.accent
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.go)
                Text("READY TO PLAY").font(Theme.display(13, .heavy)).tracking(2).foregroundStyle(Theme.go)
                Text("\(mod.title) is installed as \(mod.campaign.title).")
                    .font(.callout).foregroundStyle(Theme.text)
                Spacer()
                Button { model.justActivated = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim)
                    .help("Hide")
                    .accessibilityLabel("Hide")
            }
            HStack(spacing: 8) {
                Step(n: 1, text: "Launch the game", accent: accent)
                Arrow()
                Step(n: 2, text: "Campaign", accent: accent)
                Arrow()
                Step(n: 3, text: mod.campaign.title, accent: accent)
                Arrow()
                Step(n: 4, text: "New Campaign", accent: accent)
                Spacer(minLength: 12)
                Button { model.launchGame() } label: { Label("Launch", systemImage: "play.fill") }
                    .buttonStyle(SC2Button(kind: .primary, accent: Theme.go))
            }
            Text("The custom missions replace the original ones; there is no separate menu in the game. Start a new campaign: your existing saves are kept and come back when you deactivate it.")
                .font(.caption).foregroundStyle(Theme.dim)
        }
        .padding(16)
        .holoPanel(Theme.go, cut: 14, glow: 0.3)
    }

    private struct Step: View {
        let n: Int, text: String, accent: Color
        var body: some View {
            HStack(spacing: 6) {
                Text("\(n)")
                    .font(Theme.display(11, .heavy))
                    .foregroundStyle(.black)
                    .frame(width: 20, height: 20)
                    .background(Hexagon().fill(accent))
                Text(text.uppercased()).font(Theme.display(10.5, .semibold)).tracking(1).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(Chamfer(cut: 6).fill(accent.opacity(0.1)))
            .overlay(Chamfer(cut: 6).stroke(accent.opacity(0.45), lineWidth: 1))
        }
    }

    private struct Arrow: View {
        var body: some View {
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
        }
    }
}

struct EmptyHint: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 30, weight: .light)).foregroundStyle(Theme.cyan)
            VStack(alignment: .leading, spacing: 4) {
                Text("NO CUSTOM CAMPAIGNS YET").font(Theme.display(13, .heavy)).tracking(2)
                Text("Drag a campaign .zip onto this window, or click Import. It appears in the panel of the campaign it replaces.")
                    .font(.callout).foregroundStyle(Theme.dim)
            }
            Spacer()
            Button { model.showImporter = true } label: { Label("Import", systemImage: "plus") }
                .buttonStyle(SC2Button(kind: .primary, accent: Theme.cyan))
        }
        .padding(16)
        .holoPanel(Theme.cyan, cut: 14, glow: 0.15)
    }
}

// MARK: - Campaign panel

struct CampaignPanel: View {
    @EnvironmentObject var model: AppModel
    let campaign: Campaign

    private var list: [CampaignMod] { model.mods[campaign] ?? [] }
    private var selected: CampaignMod? { model.selection[campaign].flatMap { id in list.first { $0.id == id } } }
    private var active: CampaignMod? { model.active[campaign] }
    private var accent: Color { campaign.accent }
    /// An expansion with nothing imported or installed. The app cannot see which expansions you own,
    /// so it words these neutrally instead of saying "Original Campaign" as if the game had it.
    private var dormant: Bool {
        campaign != .wol && list.isEmpty && active == nil && model.missing[campaign] == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            nowPlaying
            Rectangle()
                .fill(LinearGradient(colors: [accent.opacity(0.7), accent.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
            library
            actions
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holoPanel(accent, glow: active == nil ? 0.12 : 0.35)
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Hexagon().fill(accent.opacity(0.18))
                Hexagon().stroke(accent, lineWidth: 1.2)
                Image(systemName: campaign.symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(accent)
            }
            .frame(width: 34, height: 38)
            .shadow(color: accent.opacity(0.6), radius: 6)
            VStack(alignment: .leading, spacing: 1) {
                TacticalLabel(campaign.faction, color: accent)
                Text(campaign.title.uppercased()).font(Theme.display(15, .heavy)).tracking(1.2).lineLimit(1)
            }
            Spacer()
            if model.warnings.contains(campaign) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.amber)
                    .help("The installed files may be incomplete. Go back to StarCraft II’s main menu and activate a campaign again.")
            }
            StatusPill(modded: active != nil, accent: accent, label: dormant ? "EMPTY" : nil)
        }
        .accessibilityElement(children: .combine)
    }

    private var nowPlaying: some View {
        VStack(alignment: .leading, spacing: 4) {
            TacticalLabel("Active campaign")
            Text(active?.title ?? (dormant ? "No custom campaign" : "Original Campaign"))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(active == nil ? Theme.dim : Theme.text)
                .lineLimit(1)
            Text(active.map { "by \($0.author)  ·  v\($0.version)" } ?? (dormant ? "Needs the \(campaign.title) campaign in your game" : "by Blizzard Entertainment"))
                .font(.caption).foregroundStyle(Theme.dim)
        }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 6) {
            TacticalLabel("Available (\(list.count))")
            if list.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tray").foregroundStyle(Theme.faint)
                    Text("No \(campaign.shortName) campaigns imported. Drop a .zip here or")
                        .font(.caption).foregroundStyle(Theme.dim)
                    Button("Import…") { model.showImporter = true }
                        .buttonStyle(.link).font(.caption)
                        .help("Choose a campaign .zip or folder. It goes to the panel of the campaign its metadata.txt names.")
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .center)
                .background(Chamfer(cut: 6).stroke(Theme.faint, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(list) { mod in row(mod) }
                    }
                }
                .frame(height: 58 + CGFloat(min(list.count, 3) - 1) * 30)
            }
            Text(selected.map { $0.description == "N/A" ? " " : $0.description } ?? " ")
                .font(.caption).foregroundStyle(Theme.dim)
                .lineLimit(2, reservesSpace: true)
            if let sel = selected { details(sel) }
        }
    }

    private func details(_ mod: CampaignMod) -> some View {
        HStack(spacing: 10) {
            Label(mod.missionCount > 0 ? "\(mod.missionCount) missions" : "No missions found", systemImage: "map")
            Label(ByteCountFormatter.string(fromByteCount: mod.sizeBytes, countStyle: .file), systemImage: "internaldrive")
            if let readme = mod.readme {
                Button { NSWorkspace.shared.open(readme) } label: { Label("Readme", systemImage: "doc.text") }
                    .buttonStyle(.link)
                    .help("Open the campaign’s readme file")
            }
            Spacer()
        }
        .font(.caption2).foregroundStyle(Theme.dim)
        .labelStyle(.titleAndIcon)
    }

    private func row(_ mod: CampaignMod) -> some View {
        let isSel = mod.id == selected?.id
        let isOn = model.isActive(mod)
        return Button { model.selection[campaign] = mod.id } label: {
            HStack(spacing: 10) {
                Image(systemName: isSel ? "rhombus.fill" : "rhombus")
                    .font(.system(size: 10)).foregroundStyle(isSel ? accent : Theme.faint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(mod.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text("\(mod.author)  ·  v\(mod.version)").font(.caption2).foregroundStyle(Theme.dim).lineLimit(1)
                }
                Spacer()
                if isOn { TacticalLabel("Active", color: Theme.go) }
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .background(Chamfer(cut: 6).fill(isSel ? accent.opacity(0.14) : Color.white.opacity(0.025)))
            .overlay(Chamfer(cut: 6).stroke(isSel ? accent.opacity(0.7) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mod.title), by \(mod.author), version \(mod.version)" + (isOn ? ", installed" : ""))
        .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
    }

    private var actions: some View {
        let alreadyOn = selected.map(model.isActive) ?? false
        return HStack(spacing: 8) {
            Button { model.activateSelected(campaign) } label: {
                Label(alreadyOn ? "Reinstall" : "Activate", systemImage: alreadyOn ? "arrow.triangle.2.circlepath" : "bolt.fill")
            }
            .buttonStyle(SC2Button(kind: .primary, accent: accent))
            .disabled(selected == nil)
            .help(alreadyOn ? "Copy this campaign’s files again (fixes a broken install)" : "Install this campaign in place of the original")
            Button { model.askDelete = selected } label: { Label("Delete", systemImage: "trash") }
                .buttonStyle(SC2Button(kind: .danger))
                .disabled(selected == nil)
                .help("Remove the selected campaign from your library (moves it to the Trash)")
            Spacer()
            Button { model.restore(campaign) } label: { Label("Deactivate", systemImage: "power") }
                .buttonStyle(SC2Button(accent: Theme.dim))
                .help("Go back to Blizzard’s original campaign. The custom campaign stays in your library, ready to activate again.")
                .disabled(active == nil && !model.warnings.contains(campaign))
        }
    }
}

struct StatusPill: View {
    let modded: Bool
    let accent: Color
    var label: String?
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(modded ? accent : Theme.faint).frame(width: 6, height: 6)
                .shadow(color: modded ? accent : .clear, radius: 3)
            Text(label ?? (modded ? "MODDED" : "ORIGINAL")).font(Theme.display(9.5, .bold)).tracking(1.4)
        }
        .foregroundStyle(modded ? accent : Theme.dim)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Chamfer(cut: 5).fill((modded ? accent : Theme.faint).opacity(0.12)))
        .overlay(Chamfer(cut: 5).stroke((modded ? accent : Theme.faint).opacity(0.6), lineWidth: 1))
    }
}

// MARK: - Console

struct ConsolePanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { model.consoleExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: model.consoleExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                        TacticalLabel("Console", color: Theme.cyan)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.cyan)
                if !model.consoleExpanded, let last = model.log.last {
                    Text(last.text).font(Theme.mono(11)).foregroundStyle(color(last)).lineLimit(1)
                }
                Spacer()
                Button("Copy") { model.copyLog() }.buttonStyle(.link).font(.caption)
                    .help("Copy the log, with your app and macOS versions, to paste into a bug report")
                if model.consoleExpanded {
                    Button("Clear") { model.log.removeAll() }.buttonStyle(.link).font(.caption)
                }
            }
            if model.consoleExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(model.log) { line in
                                Text("› " + line.text)
                                    .foregroundStyle(color(line))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                            }
                        }
                        .font(Theme.mono(11))
                        .textSelection(.enabled)
                    }
                    .frame(height: 130)
                    .onAppear { if let l = model.log.last { proxy.scrollTo(l.id, anchor: .bottom) } }
                    .onChange(of: model.log.count) { _ in
                        if let last = model.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Chamfer(cut: 8).fill(Color.black.opacity(0.45)))
        .overlay(Chamfer(cut: 8).stroke(Theme.cyan.opacity(0.25), lineWidth: 1))
    }

    private func color(_ l: LogLine) -> Color {
        l.isError ? Theme.danger : l.isWarning ? Theme.amber : Theme.cyan.opacity(0.85)
    }
}

struct Footer: View {
    var body: some View {
        HStack {
            Text("Drop .zip files or folders anywhere to import")
            Spacer()
            Text("Based on SC2CCM © 2022 7thAce & GiantGrantGames (MIT). Unofficial; not affiliated with Blizzard.")
        }
        .font(.caption2)
        .foregroundStyle(Theme.faint)
    }
}
