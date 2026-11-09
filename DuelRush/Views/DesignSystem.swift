import SwiftUI

struct JewelIcon: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let symbol: String
    var color: Color = RushTheme.accent
    var size: CGFloat = 56
    var body: some View {
        let _ = interfaceLanguage
        Image(systemName: symbol).font(.system(size: size * 0.43, weight: .semibold))
            .foregroundStyle(.white).frame(width: size, height: size)
            .background(LinearGradient(colors: [color.opacity(0.7), color], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: size * 0.32))
            .overlay(RoundedRectangle(cornerRadius: size * 0.32).strokeBorder(.white.opacity(0.3)))
            .shadow(color: color.opacity(0.2), radius: 10, x: 0, y: 5).accessibilityHidden(true)
    }
}

struct FeatureTile: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let title: String
    let detail: String
    let symbol: String
    var color: Color = RushTheme.teal
    var body: some View {
        let _ = interfaceLanguage
        RushCard {
            HStack(spacing: 18) {
                JewelIcon(symbol: symbol, color: color)
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.subheadline.bold()).foregroundStyle(color)
            }.padding(.vertical, 8)
        }
    }
}

struct SoftButtonStyle: ButtonStyle {
    var color: Color = RushTheme.teal
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.bold()).padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 44).foregroundStyle(color)
            .background(color.opacity(configuration.isPressed ? 0.23 : 0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.18)))
            .opacity(isEnabled ? 1 : 0.4)
    }
}

struct RushField<Content: View>: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let title: String
    let symbol: String
    let content: Content
    init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.symbol = symbol; self.content = content()
    }
    var body: some View {
        let _ = interfaceLanguage
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(RushTheme.teal).frame(width: 22)
                content
            }.padding(16).background(RushTheme.background, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.06)))
        }
    }
}

struct LeagueBadge: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let id: String
    var size: CGFloat = 64
    private var tier: Int { ["EMBER", "COPPER", "SILVER", "GOLD", "SAPPHIRE", "EMERALD", "RUBY", "OBSIDIAN", "DIAMOND", "LEGEND"].firstIndex(of: id.uppercased()) ?? 0 }
    private var color: Color { [.orange, Color(red: 0.73, green: 0.39, blue: 0.22), .gray, RushTheme.gold, .blue, RushTheme.teal, .red, .purple, .cyan, Color(red: 0.85, green: 0.54, blue: 0.12)][tier] }
    private var symbol: String { ["flame.fill", "shield.fill", "moon.fill", "star.fill", "hexagon.fill", "leaf.fill", "heart.fill", "sparkles", "diamond.fill", "crown.fill"][tier] }
    var body: some View {
        let _ = interfaceLanguage
        ZStack {
            Circle().fill(color.opacity(0.08)).frame(width: size * 1.18, height: size * 1.18)
            BadgeShield().fill(LinearGradient(colors: [color.opacity(0.6), color, color.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
            BadgeShield().stroke(.white.opacity(0.7), lineWidth: size * 0.035).padding(size * 0.065)
            Image(systemName: symbol).font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
            if tier >= 7 {
                Image(systemName: "laurel.leading").font(.system(size: size * 0.5)).foregroundStyle(color).offset(x: -size * 0.42)
                Image(systemName: "laurel.trailing").font(.system(size: size * 0.5)).foregroundStyle(color).offset(x: size * 0.42)
            }
        }.frame(width: size, height: size).shadow(color: color.opacity(0.2), radius: 10, y: 5)
            .accessibilityLabel(L10n.text("Значок лиги \(id)"))
    }
}

private struct BadgeShield: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX * 0.92, y: rect.height * 0.2))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.height * 0.78))
            path.addQuadCurve(to: CGPoint(x: rect.width * 0.08, y: rect.height * 0.2), control: CGPoint(x: rect.minX, y: rect.height * 0.78))
            path.closeSubpath()
        }
    }
}

/// Word chips keep their natural width and wrap, including at larger text sizes.
struct WordFlow: Layout {
    var spacing: CGFloat = 10
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? 320).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(subviews, width: bounds.width)
        for (index, point) in layout.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .topLeading, proposal: ProposedViewSize(width: min(subviews[index].sizeThatFits(.unspecified).width, bounds.width), height: nil))
        }
    }
    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0; var y: CGFloat = 0; var rowHeight: CGFloat = 0; var points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            points.append(CGPoint(x: x, y: y)); x += min(size.width, width) + spacing; rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), points)
    }
}

struct FlipCard<Front: View, Back: View>: View {
    var flipped: Bool
    var front: Front
    var back: Back
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(flipped: Bool, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        self.flipped = flipped
        self.front = front()
        self.back = back()
    }

    var body: some View {
        if reduceMotion {
            if flipped { back } else { front }
        } else {
            FlipCardStack(progress: flipped ? 1 : 0, front: front, back: back)
                .animation(.spring(response: 0.48, dampingFraction: 0.86), value: flipped)
        }
    }
}

private struct FlipCardStack<Front: View, Back: View>: View, Animatable {
    var progress: Double
    var front: Front
    var back: Back
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let angle = progress * 180
        let showBack = MotionReveal.showsBack(progress: progress)
        ZStack {
            front.opacity(showBack ? 0 : 1).accessibilityHidden(showBack).allowsHitTesting(!showBack)
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showBack ? 1 : 0)
                .accessibilityHidden(!showBack)
                .allowsHitTesting(showBack)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
    }
}

struct ArrivalModifier: ViewModifier {
    let index: Int
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || visible ? 1 : 0)
            .offset(y: reduceMotion || visible ? 0 : 16)
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82).delay(MotionReveal.stagger(index: index)), value: visible)
    }
}

struct AnswerNudge: ViewModifier {
    let correct: Bool
    let checked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shift: CGFloat = 0
    @State private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .offset(x: shift)
            .scaleEffect(scale)
            .onChange(of: checked) { _, isChecked in
                guard isChecked, !reduceMotion else {
                    shift = 0
                    scale = 1
                    return
                }
                if correct {
                    scale = 0.96
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.58)) { scale = 1 }
                } else {
                    Task { await shake() }
                }
            }
    }

    private func shake() async {
        for step in [CGFloat(12), -10, 7, -4, 0] {
            withAnimation(.easeOut(duration: 0.05)) { shift = step }
            try? await Task.sleep(for: .milliseconds(55))
        }
    }
}

struct ShineSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var travel = false

    var body: some View {
        GeometryReader { geo in
            if !reduceMotion {
                LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(width: max(28, geo.size.width * 0.28))
                    .rotationEffect(.degrees(18))
                    .offset(x: travel ? geo.size.width : -geo.size.width * 0.45)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.9).delay(0.45)) { travel = true }
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SearchRipple: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Image(systemName: "person.2.fill").font(.title2).foregroundStyle(RushTheme.accent)
                    .frame(width: 88, height: 88)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    let cycle = 2.6
                    let time = context.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<3, id: \.self) { index in
                            let phase = ((time / cycle) + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                            Circle()
                                .stroke(RushTheme.accent.opacity(0.28 * (1 - phase)), lineWidth: 2)
                                .scaleEffect(0.42 + 0.58 * phase)
                        }
                        Circle().fill(RushTheme.accent.opacity(0.12)).frame(width: 54, height: 54)
                        Image(systemName: "person.2.fill").font(.title3).foregroundStyle(RushTheme.accent)
                    }
                    .frame(width: 96, height: 96)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
