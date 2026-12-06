// Status banners, the progress indicator and the welcome / help sheet.

import SwiftUI
import AppKit

/// "BETA 1.2.1": this build is still being tested.
struct ChannelBadge: View {
    let channel: String
    var body: some View {
        Text("\(channel.uppercased()) \(AppModel.version.split(separator: "-").first ?? "")")
            .font(Theme.display(9, .heavy)).tracking(1.2)
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay(Chamfer(cut: 4).stroke(Theme.amber.opacity(0.8), lineWidth: 1))
            .help("This is a \(channel) version: it has only been tested with Wings of Liberty. Please report problems on GitHub.")
            .accessibilityLabel("\(channel) version")
    }
}

struct BusyIndicator: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            if let value = model.progressValue {
                ProgressView(value: value).frame(width: 110).tint(Theme.cyan)
            } else {
                ProgressView().controlSize(.small).tint(Theme.cyan)
            }
            TacticalLabel(model.progressText ?? "Working…", color: Theme.cyan)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 220, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.progressText ?? "Working")
        .accessibilityValue(model.progressValue.map { "\(Int($0 * 100)) percent" } ?? "")
    }
}

/// A slim one-line banner with an icon, a message and optional buttons.
private struct Strip<Buttons: View>: View {
    let icon: String
    let color: Color
    let title: String
    let text: String
    @ViewBuilder var buttons: Buttons

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).font(.system(size: 16, weight: .semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased()).font(Theme.display(11.5, .heavy)).tracking(1.6).foregroundStyle(color)
                Text(text).font(.callout).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            buttons
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .holoPanel(color, cut: 12, glow: 0.2)
        .accessibilityElement(children: .contain)
    }
}

struct RunningBanner: View {
    var body: some View {
        Strip(icon: "exclamationmark.triangle.fill", color: Theme.amber, title: "StarCraft II is running",
              text: "Only switch campaigns from the game’s main menu, never during a mission. Quitting the game is safest.") {
            EmptyView()
        }
    }
}

struct MissingBanner: View {
    @EnvironmentObject var model: AppModel
    let campaign: Campaign
    let gone: MissingInstall

    var body: some View {
        Strip(icon: "exclamationmark.arrow.triangle.2.circlepath", color: Theme.amber,
              title: "\(campaign.title): campaign files missing",
              text: "“\(gone.title)” was installed, but its files are gone. A game update or Battle.net’s “Scan and Repair” can remove them. "
                + (gone.mod == nil ? "It is no longer in your library, so import it again to reinstall it." : "Reinstall it to keep playing.")) {
            if let mod = gone.mod {
                Button { model.activate(mod) } label: { Label("Reinstall", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(SC2Button(kind: .primary, accent: Theme.amber))
            }
            Button("Forget") { model.forgetMissing(campaign) }
                .buttonStyle(SC2Button(accent: Theme.dim))
                .help("Stop reminding me; keep Blizzard’s original campaign")
        }
    }
}

struct UpdateBanner: View {
    @EnvironmentObject var model: AppModel
    let update: AvailableUpdate

    var body: some View {
        Strip(icon: "arrow.down.circle.fill", color: Theme.cyan, title: "Update available",
              text: "Version \(update.version) is out (you have \(AppModel.version)). Download it, then replace the app in Applications.") {
            Button { NSWorkspace.shared.open(update.url) } label: { Label("Download", systemImage: "arrow.down") }
                .buttonStyle(SC2Button(kind: .primary, accent: Theme.cyan))
            Button { model.update = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(Theme.dim)
                .help("Hide").accessibilityLabel("Hide")
        }
    }
}

// MARK: - Welcome / help

struct HelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var model: AppModel

    private let faq: [(String, String)] = [
        ("Where do I play the custom campaign?",
         "There is no separate menu. In StarCraft II, open Campaign, pick the campaign it replaces (for example Wings of Liberty) and choose New Campaign."),
        ("Do I need the expansions?",
         "Custom campaigns replace one of the game’s campaigns, so you will normally need that campaign in your game. Wings of Liberty is free; Heart of the Swarm, Legacy of the Void and Nova Covert Ops are separate purchases. The app can’t see what you own, so it shows an expansion’s full panel only once you import a campaign for it."),
        ("Are my original saves safe?",
         "Yes. Start a new campaign for the custom one. Your old saves stay where they are and work again once you deactivate it."),
        ("How do I go back to normal StarCraft II?",
         "Click Deactivate in that campaign’s panel. The custom campaign stays in your library, ready to activate again."),
        ("What is the difference between Deactivate and Delete?",
         "Deactivate removes the installed copy and brings back Blizzard’s campaign. Delete removes the campaign from your library (to the Trash), with the dependency files no other campaign needs."),
        ("Where do I find campaigns?",
         "The original CCM community shares campaigns on its [Discord server](https://discord.gg/UCDyZyr6gg) (#getting-started); makers also post on their own pages. A campaign is a .zip with a metadata.txt that says which campaign it replaces."),
        ("My campaign disappeared after a game update.",
         "Updates and “Scan and Repair” can wipe the installed files. The app notices and shows a Reinstall button."),
        ("The game crashes or a mission won’t load.",
         "Usually a missing dependency (.SC2Mod). Import the campaign’s zip again, then click Reinstall. If it still fails, click Copy in the console and send the log to the campaign maker."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                TacticalLabel("Welcome, Commander", color: Theme.cyan)
                Text("HOW IT WORKS").font(Theme.display(22, .heavy)).tracking(2)
            }
            HStack(alignment: .top, spacing: 12) {
                card(1, "square.and.arrow.down", "Import",
                     "Drag a campaign’s .zip (or folder) onto the window, or click Import.")
                card(2, "bolt.fill", "Activate",
                     "In the panel of the campaign it replaces, select it and click Activate.")
                card(3, "play.fill", "Play",
                     "Launch StarCraft II → Campaign → that campaign → New Campaign.")
            }
            Rectangle().fill(Theme.faint).frame(height: 1)
            TacticalLabel("Questions")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(faq, id: \.0) { q, a in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(q).font(.system(size: 13, weight: .semibold))
                            Text(.init(a)).font(.callout).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                if !AppModel.updateRepo.isEmpty {
                    Toggle("Check for updates once a day", isOn: $model.autoUpdateCheck)
                        .toggleStyle(.checkbox).font(.caption).foregroundStyle(Theme.dim)
                        .help("Asks GitHub whether a newer version exists. Sends only your IP address, like any web request.")
                } else {
                    Text("Original by 7thAce & GiantGrantGames. Unofficial Mac port.").font(.caption).foregroundStyle(Theme.faint)
                }
                Button("About") { model.showAbout() }.buttonStyle(.link).font(.caption)
                Spacer()
                Button("Got It") { dismiss() }
                    .buttonStyle(SC2Button(kind: .primary, accent: Theme.cyan))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 680, height: 640)
        .background(LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom))
        .foregroundStyle(Theme.text)
        .preferredColorScheme(.dark)
    }

    private func card(_ n: Int, _ icon: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(n)").font(Theme.display(12, .heavy)).foregroundStyle(.black)
                    .frame(width: 22, height: 22).background(Hexagon().fill(Theme.cyan))
                Image(systemName: icon).foregroundStyle(Theme.cyan)
                Text(title.uppercased()).font(Theme.display(12, .heavy)).tracking(1.4)
            }
            Text(text).font(.callout).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .holoPanel(Theme.cyan, cut: 10, glow: 0.12)
        .accessibilityElement(children: .combine)
    }
}
