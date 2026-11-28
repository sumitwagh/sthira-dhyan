import SwiftUI

// MARK: - Colours (light / dark), matching the web app's tokens

extension Color {
    init(light: UInt, dark: UInt) {
        self = Color(UIColor { tc in
            let v = tc.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
    static let bg = Color(light: 0xF2EDE2, dark: 0x161A15)
    static let surface = Color(light: 0xFBF8F1, dark: 0x1E231C)
    static let sunk = Color(light: 0xE8E1D2, dark: 0x252B22)
    static let line = Color(light: 0xD9CFBC, dark: 0x363E31)
    static let ink = Color(light: 0x283025, dark: 0xE9E5D9)
    static let muted = Color(light: 0x5F6757, dark: 0xAEB2A0)
    static let faint = Color(light: 0x8A8F7E, dark: 0x858A78)
    static let sage = Color(light: 0x566E51, dark: 0x9BB48D)
    static let sageDeep = Color(light: 0x3A4D35, dark: 0xC5D7B8)
    static let sageSoft = Color(light: 0xDDE4D3, dark: 0x2A3526)
    static let onSage = Color(light: 0xF8F6EE, dark: 0x16200F)
    static let kesar = Color(light: 0xA4561F, dark: 0xE5A270)
    static let kesarSoft = Color(light: 0xF5E4D3, dark: 0x3A2A1C)
    static let paper = Color(light: 0xF8F1E3, dark: 0x221F18)
    static let good = Color(light: 0x4E7A4A, dark: 0x9BC28F)
    static let warn = Color(light: 0xA66A2C, dark: 0xE0A866)
}

// MARK: - Fonts (bundled: Mukta, Tiro Devanagari Marathi, Tiro Devanagari Sanskrit)

extension Font {
    static func ui(_ size: CGFloat = 17, _ weight: Font.Weight = .regular) -> Font {
        let name = weight == .semibold || weight == .bold ? "Mukta-SemiBold" : weight == .medium ? "Mukta-Medium" : "Mukta-Regular"
        return .custom(name, size: size, relativeTo: .body)
    }
    static func display(_ size: CGFloat) -> Font { .custom("TiroDevaMarathi-Regular", size: size, relativeTo: .title) }
    static func sanskrit(_ size: CGFloat) -> Font { .custom("TiroDevaSanskrit-Regular", size: size, relativeTo: .title3) }
}

// MARK: - Reusable pieces

struct Orb: View {
    var breathing = true
    var scale: CGFloat? = nil
    var duration: Double = 4
    @State private var pulse = false
    static let alphas: [Double] = [0.12, 0.16, 0.22, 0.5]
    static let rings: [CGFloat] = [1, 0.78, 0.56, 0.36]

    var body: some View {
        let s = scale ?? (pulse ? 1 : 0.72)
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .fill(Color.sage.opacity(Orb.alphas[i]))
                    .scaleEffect(Orb.rings[i])
            }
        }
        .scaleEffect(s)
        .animation(scale != nil ? .easeInOut(duration: duration) : .easeInOut(duration: 5).repeatForever(autoreverses: true), value: s)
        .onAppear { if breathing && scale == nil { pulse = true } }
        .accessibilityHidden(true)
    }
}

struct Chip: View {
    let text: String
    var tint: Color = .muted
    var bg: Color = .sunk
    var body: some View {
        Text(text).font(.ui(13, .medium)).foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(bg, in: Capsule())
    }
}

struct Eyebrow: View {
    let text: String
    var body: some View { Text(text).font(.ui(14, .semibold)).foregroundStyle(Color.muted) }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.display(22)).foregroundStyle(Color.ink)
            Spacer()
            if let trailing { Text(trailing).font(.ui(13)).foregroundStyle(Color.muted) }
        }
    }
}

struct VerseBlock: View {
    let verse: String
    let ref: String
    var small = false
    var body: some View {
        VStack(spacing: 14) {
            Rectangle().fill(Color.kesar.opacity(0.35)).frame(width: 120, height: 1)
            VStack(spacing: 4) {
                ForEach(Array(verse.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                    Text(String(line)).font(.sanskrit(small ? 18 : 21)).multilineTextAlignment(.center).foregroundStyle(Color.ink)
                }
            }
            Rectangle().fill(Color.kesar.opacity(0.35)).frame(width: 120, height: 1)
            Text(ref).font(.ui(13, .medium)).foregroundStyle(Color.kesar).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18).padding(.horizontal, 14)
        .background(Color.paper, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Tag: View {
    let text: String
    var source = false
    var body: some View {
        Text(text).font(.ui(12, .medium))
            .foregroundStyle(source ? Color.kesar : Color.sageDeep)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(source ? Color.kesarSoft : Color.sageSoft, in: Capsule())
    }
}

struct Card<C: View>: View {
    var bg: Color = .surface
    var stroke: Color? = .line
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(bg, in: RoundedRectangle(cornerRadius: 18))
            .overlay { if let stroke { RoundedRectangle(cornerRadius: 18).stroke(stroke, lineWidth: 1) } }
    }
}

struct PrimaryButton: ButtonStyle {
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.ui(small ? 15 : 16, .medium))
            .padding(.horizontal, small ? 14 : 20).padding(.vertical, small ? 8 : 12)
            .foregroundStyle(Color.onSage)
            .background(Color.sage.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
    }
}

struct SecondaryButton: ButtonStyle {
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.ui(small ? 15 : 16, .medium))
            .padding(.horizontal, small ? 14 : 20).padding(.vertical, small ? 8 : 12)
            .foregroundStyle(Color.sageDeep)
            .background(Color.surface, in: Capsule())
            .overlay(Capsule().stroke(Color.line))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Selectable pill used for options and filters.
struct Pill: View {
    let text: String
    let selected: Bool
    var locked = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if locked { Image(systemName: "lock.fill").font(.system(size: 11)) }
                Text(text).font(.ui(15))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(selected ? Color.onSage : Color.ink)
            .background(selected ? Color.sage : Color.surface, in: Capsule())
            .overlay(Capsule().stroke(selected ? Color.sage : Color.line))
            .opacity(locked ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Simple wrapping layout for pills and chips.
struct Flow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

struct Meter: View {
    let value: Double
    var tint: Color = .sage
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.line)
                Capsule().fill(tint).frame(width: g.size.width * min(1, max(0, value)))
            }
        }.frame(height: 6)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(26)).foregroundStyle(Color.ink).monospacedDigit()
            Text(label).font(.ui(12)).foregroundStyle(Color.muted)
        }
    }
}

struct LessonBadge: View {
    let state: Store.LessonState
    let label: String
    var body: some View {
        ZStack {
            Circle().fill(state == .done ? Color.sage : Color.clear)
            Circle().stroke(state == .locked ? Color.line : Color.sage, lineWidth: 1.5)
            switch state {
            case .done: Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.onSage)
            case .locked: Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(Color.faint)
            case .next: Text(label).font(.ui(12, .semibold)).foregroundStyle(Color.sageDeep)
            }
        }
        .frame(width: 34, height: 34)
    }
}

struct SafetyBox: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(T("safety_title"), systemImage: "exclamationmark.triangle").font(.ui(15, .semibold)).foregroundStyle(Color.warn)
            ForEach(items, id: \.self) { Text("• " + $0).font(.ui(15)).foregroundStyle(Color.ink) }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.warn.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.warn.opacity(0.6)))
    }
}

/// SF Symbol illustration for each lesson's demonstration step.
struct DemoView: View {
    let kind: String
    @State private var on = false
    static let symbols: [String: String] = [
        "breath": "wind", "posture": "figure.mind.and.body", "space": "house", "thoughts": "cloud",
        "chart": "chart.line.uptrend.xyaxis", "steps": "stairs", "calendar": "calendar", "nostril": "nose",
        "bee": "waveform", "lying": "bed.double", "senses": "eye", "point": "scope", "heart": "heart",
        "chariot": "arrow.triangle.branch", "lamp": "flame", "mirror": "person.crop.circle.badge.questionmark",
        "steps8": "chart.bar", "ocean": "water.waves", "clock": "clock", "paths": "point.topleft.down.to.point.bottomright.curvepath",
        "wave": "waveform.path", "lungs": "lungs"
    ]
    var body: some View {
        ZStack {
            Orb(breathing: true).frame(width: 220, height: 220)
            if kind == "om" {
                Text("ॐ").font(.sanskrit(90)).foregroundStyle(Color.sageDeep)
            } else {
                Image(systemName: DemoView.symbols[kind] ?? "wind")
                    .font(.system(size: 64, weight: .light)).foregroundStyle(Color.sageDeep)
                    .symbolEffect(.pulse, options: .repeating, isActive: on)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 240)
        .background(Color.sunk, in: RoundedRectangle(cornerRadius: 20))
        .onAppear { on = true }
        .accessibilityLabel(T("demo_" + kind))
    }
}

struct Toast: View {
    let text: String
    var body: some View {
        Text(text).font(.ui(15)).foregroundStyle(Color.bg)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 14))
            .shadow(radius: 8, y: 4)
            .padding(.horizontal, 20)
    }
}
