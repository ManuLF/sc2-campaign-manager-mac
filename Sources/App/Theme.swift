// Visual theme: a dark, sci-fi "command console" look with one accent colour per campaign.
// Everything is drawn in code; no game artwork is used.

import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Theme {
    static let bgTop = Color(hex: 0x0B1626)
    static let bgBottom = Color(hex: 0x02050A)
    static let panelTop = Color(hex: 0x10213A, alpha: 0.92)
    static let panelBottom = Color(hex: 0x070F1C, alpha: 0.92)
    static let text = Color(hex: 0xDCE8F5)
    static let dim = Color(hex: 0x7D93AB)
    static let faint = Color(hex: 0x3A5068)
    static let cyan = Color(hex: 0x4FC8FF)
    static let go = Color(hex: 0x52E07C)
    static let danger = Color(hex: 0xFF5A5F)
    static let amber = Color(hex: 0xFFB547)

    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
    static func mono(_ size: CGFloat) -> Font { .system(size: size, design: .monospaced) }
}

extension Campaign {
    var accent: Color {
        switch self {
        case .wol: return Color(hex: 0x3FA9F5)
        case .hots: return Color(hex: 0xB866FF)
        case .lotv: return Color(hex: 0xF5C451)
        case .nco: return Color(hex: 0x3DE0B0)
        case .none: return Theme.dim
        }
    }

    var faction: String {
        switch self {
        case .wol: return "Terran"
        case .hots: return "Zerg"
        case .lotv: return "Protoss"
        case .nco: return "Covert Ops"
        case .none: return ""
        }
    }

    var symbol: String {
        switch self {
        case .wol: return "shield.lefthalf.filled"
        case .hots: return "allergens"
        case .lotv: return "rhombus.fill"
        case .nco: return "scope"
        case .none: return "questionmark"
        }
    }
}

/// Rectangle with the top-left and bottom-right corners cut at 45°.
struct Chamfer: Shape {
    var cut: CGFloat = 14

    func path(in r: CGRect) -> Path {
        let c = min(cut, r.width / 4, r.height / 4)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }
}

/// Translucent panel with a glowing accent edge and corner brackets.
struct HoloPanel: ViewModifier {
    var accent: Color
    var cut: CGFloat = 16
    var glow: Double = 0.22

    func body(content: Content) -> some View {
        content
            .background(
                Chamfer(cut: cut).fill(LinearGradient(colors: [Theme.panelTop, Theme.panelBottom],
                                                      startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                Chamfer(cut: cut).stroke(
                    LinearGradient(colors: [accent.opacity(0.85), accent.opacity(0.2), accent.opacity(0.6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) { CornerTick(accent: accent).padding(6) }
            .overlay(alignment: .bottomLeading) { CornerTick(accent: accent).rotationEffect(.degrees(180)).padding(6) }
            .shadow(color: accent.opacity(glow), radius: 14)
    }
}

private struct CornerTick: View {
    var accent: Color
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 12, y: 0)); p.addLine(to: CGPoint(x: 12, y: 12))
        }
        .stroke(accent, lineWidth: 2)
        .frame(width: 12, height: 12)
    }
}

extension View {
    func holoPanel(_ accent: Color, cut: CGFloat = 16, glow: Double = 0.22) -> some View {
        modifier(HoloPanel(accent: accent, cut: cut, glow: glow))
    }
}

/// Small spaced-out uppercase label, used for section titles.
struct TacticalLabel: View {
    var text: String
    var color: Color = Theme.dim
    init(_ text: String, color: Color = Theme.dim) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased())
            .font(Theme.display(10, .semibold))
            .tracking(1.6)
            .foregroundStyle(color)
    }
}

struct SC2Button: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind = .secondary
    var accent: Color = Theme.cyan
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let tint: Color = kind == .danger ? Theme.danger : accent
        let pressed = configuration.isPressed
        return configuration.label
            .font(Theme.display(11, .bold))
            .tracking(1.2)
            .textCase(.uppercase)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(kind == .primary ? Color.black.opacity(0.85) : tint)
            .background(
                Chamfer(cut: 7).fill(
                    kind == .primary
                        ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(pressed ? 0.75 : 1), tint.opacity(0.7)],
                                                       startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle(tint.opacity(pressed ? 0.22 : 0.08))
                )
            )
            .overlay(Chamfer(cut: 7).stroke(tint.opacity(kind == .primary ? 1 : 0.6), lineWidth: 1))
            .shadow(color: tint.opacity(kind == .primary && isEnabled ? 0.55 : 0), radius: 8)
            .opacity(isEnabled ? 1 : 0.3)
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .contentShape(Chamfer(cut: 7))
    }
}

/// Deep-space backdrop: gradient, a faint tactical grid and scattered stars.
struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.cyan.opacity(0.10), .clear], center: .top, startRadius: 10, endRadius: 650)
            Canvas { ctx, size in
                // Grid
                var grid = Path()
                let step: CGFloat = 44
                stride(from: 0, through: size.width, by: step).forEach { x in
                    grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                stride(from: 0, through: size.height, by: step).forEach { y in
                    grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                ctx.stroke(grid, with: .color(Theme.cyan.opacity(0.035)), lineWidth: 1)
                // Stars (deterministic pseudo-random)
                var seed: UInt64 = 0x5C2
                func next() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
                }
                for _ in 0..<140 {
                    let x = next() * size.width, y = next() * size.height
                    let r = 0.4 + next() * 1.1
                    let a = 0.15 + next() * 0.5
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(a)))
                }
            }
        }
        .ignoresSafeArea()
    }
}
