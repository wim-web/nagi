import SwiftUI
import NagiCore

// MARK: - パレット（ライト / ダーク対応）

private func dynamic(_ light: NSColor, _ dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

private enum Palette {
    static let ink = dynamic(NSColor(red: 0.16, green: 0.20, blue: 0.29, alpha: 1),
                             NSColor(red: 0.93, green: 0.95, blue: 0.99, alpha: 1))
    static let sub = dynamic(NSColor(red: 0.38, green: 0.43, blue: 0.52, alpha: 1),
                             NSColor(red: 0.68, green: 0.74, blue: 0.84, alpha: 1))
    static let sky = dynamic(NSColor(red: 0.20, green: 0.52, blue: 0.93, alpha: 1),
                             NSColor(red: 0.45, green: 0.70, blue: 1.0, alpha: 1))
    static let skyDeep = dynamic(NSColor(red: 0.12, green: 0.40, blue: 0.82, alpha: 1),
                                 NSColor(red: 0.28, green: 0.55, blue: 0.95, alpha: 1))
    static let rose = dynamic(NSColor(red: 0.86, green: 0.35, blue: 0.42, alpha: 1),
                              NSColor(red: 0.98, green: 0.52, blue: 0.58, alpha: 1))
    static let amber = dynamic(NSColor(red: 0.82, green: 0.50, blue: 0.16, alpha: 1),
                               NSColor(red: 0.99, green: 0.74, blue: 0.42, alpha: 1))
    static let glass = dynamic(NSColor(white: 1.0, alpha: 0.52),
                               NSColor(red: 0.18, green: 0.23, blue: 0.34, alpha: 0.52))
    static let glassStrong = dynamic(NSColor(white: 1.0, alpha: 0.78),
                                     NSColor(red: 0.22, green: 0.28, blue: 0.40, alpha: 0.72))
    static let capsule = dynamic(NSColor(white: 1.0, alpha: 0.66),
                                 NSColor(white: 1.0, alpha: 0.11))
    static let capsuleHover = dynamic(NSColor(white: 1.0, alpha: 0.92),
                                      NSColor(white: 1.0, alpha: 0.20))
    static let stroke = dynamic(NSColor(white: 1.0, alpha: 0.90),
                                NSColor(white: 1.0, alpha: 0.16))
    static let hairline = dynamic(NSColor(red: 0.25, green: 0.32, blue: 0.45, alpha: 0.10),
                                  NSColor(white: 1.0, alpha: 0.10))
    static let field = dynamic(NSColor(white: 1.0, alpha: 0.72),
                               NSColor(white: 1.0, alpha: 0.10))
    static let toggleOn = dynamic(NSColor(red: 0.11, green: 0.44, blue: 0.94, alpha: 1),
                                  NSColor(red: 0.26, green: 0.58, blue: 1.0, alpha: 1))
}

private struct PanelBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if scheme == .dark {
                LinearGradient(colors: [
                    Color(red: 0.10, green: 0.13, blue: 0.23),
                    Color(red: 0.15, green: 0.17, blue: 0.31),
                    Color(red: 0.23, green: 0.19, blue: 0.31)
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                LinearGradient(colors: [
                    Color(red: 0.72, green: 0.87, blue: 1.0),
                    Color(red: 0.90, green: 0.84, blue: 1.0),
                    Color(red: 1.0, green: 0.87, blue: 0.84),
                    Color(red: 1.0, green: 0.93, blue: 0.83)
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            // 空に浮かぶ柔らかい光
            Circle()
                .fill(Color.white.opacity(scheme == .dark ? 0.06 : 0.35))
                .frame(width: 220, height: 220)
                .blur(radius: 50)
                .offset(x: -110, y: -220)
            Circle()
                .fill((scheme == .dark ? Color(red: 0.55, green: 0.42, blue: 0.85) : Color(red: 1.0, green: 0.66, blue: 0.74)).opacity(0.30))
                .frame(width: 200, height: 200)
                .blur(radius: 60)
                .offset(x: 120, y: 240)
        }
        .ignoresSafeArea()
    }
}

// MARK: - イラスト（眠る白いアザラシと三日月）

private struct SleepIllustration: View {
    var sleeping: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            // 180x92 の固定ローカル座標で描き、キャンバス中央に収める
            let s = min(size.width / 180, size.height / 92)
            let ox = (size.width - 180 * s) / 2
            let oy = (size.height - 92 * s) / 2
            func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
            func R(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s)
            }

            // 三日月
            let mc = P(150, 23)
            let mr = 12 * s
            var crescent = Path()
            crescent.addArc(center: mc, radius: mr, startAngle: .degrees(55), endAngle: .degrees(305), clockwise: false)
            crescent.addQuadCurve(to: P(150 + 12 * 0.57, 23 + 12 * 0.82),
                                  control: P(150 + 12 * 0.05, 23 - 12 * 0.25))
            crescent.closeSubpath()
            context.fill(crescent, with: .color(Color(red: 1.0, green: 0.91, blue: 0.62).opacity(0.95)))

            // 星
            let stars: [(CGFloat, CGFloat, CGFloat)] = [
                (128, 16, 2.6), (112, 28, 1.8), (160, 42, 1.8), (22, 18, 2.2), (40, 30, 1.6)
            ]
            for (x, y, r) in stars {
                context.fill(Path(ellipseIn: R(x - r, y - r, r * 2, r * 2)),
                             with: .color(Color.white.opacity(0.92)))
            }

            // 淡いブルーのもくもく雲（重なり合う一体の雲）
            let cloudColor = Color(red: 0.86, green: 0.93, blue: 1.0).opacity(scheme == .dark ? 0.42 : 0.95)
            let cloudLight = Color.white.opacity(scheme == .dark ? 0.30 : 0.92)
            let cloudShadow = Color(red: 0.66, green: 0.78, blue: 0.97).opacity(scheme == .dark ? 0.28 : 0.60)
            let puffs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (54, 76, 21, 14), (78, 78, 25, 17), (104, 77, 24, 16),
                (128, 79, 19, 13), (44, 81, 16, 10), (142, 82, 13, 9)
            ]
            // 雲の影
            for (cx, cy, rx, ry) in puffs {
                context.fill(Path(ellipseIn: R(cx - rx, cy - ry + 2.5, rx * 2, ry * 2)),
                             with: .color(cloudShadow))
            }
            // 雲のベース
            context.fill(Path(roundedRect: R(38, 72, 112, 16), cornerRadius: 8 * s),
                         with: .color(cloudColor))
            // もくもくの本体
            for (cx, cy, rx, ry) in puffs {
                context.fill(Path(ellipseIn: R(cx - rx, cy - ry, rx * 2, ry * 2)),
                             with: .color(cloudColor))
            }
            // 上面のハイライト
            for (cx, cy, rx, ry) in puffs.prefix(3) {
                context.fill(Path(ellipseIn: R(cx - rx * 0.55, cy - ry * 0.85, rx * 1.1, ry * 0.85)),
                             with: .color(cloudLight))
            }

            // 白いアザラシの赤ちゃん（体・頭・手足・尾がつながる）
            let bodyColor = Color(red: 1.0, green: 0.99, blue: 0.97)
            let shade = Color(red: 0.74, green: 0.83, blue: 0.96).opacity(scheme == .dark ? 0.40 : 0.55)

            // 後ろの尾びれ（胴体に重ねて接続）
            var tail = Path()
            tail.move(to: P(112, 68))
            tail.addQuadCurve(to: P(132, 61), control: P(124, 60))
            tail.addQuadCurve(to: P(129, 69), control: P(135, 65))
            tail.addQuadCurve(to: P(131, 76), control: P(135, 73))
            tail.addQuadCurve(to: P(113, 73), control: P(123, 76))
            tail.closeSubpath()
            context.fill(tail, with: .color(bodyColor))
            context.stroke(tail, with: .color(shade), lineWidth: 0.8 * s)

            // 胴体
            let bodyRect = R(64, 48, 62, 32)
            context.fill(Path(ellipseIn: bodyRect.offsetBy(dx: 0, dy: 2 * s)), with: .color(shade))
            context.fill(Path(ellipseIn: bodyRect), with: .color(bodyColor))

            // 後ろ足
            context.fill(Path(ellipseIn: R(108, 70, 15, 9)), with: .color(bodyColor))
            context.stroke(Path(ellipseIn: R(108, 70, 15, 9)), with: .color(shade), lineWidth: 0.8 * s)

            // 前足
            var frontFlipper = Path()
            frontFlipper.move(to: P(74, 68))
            frontFlipper.addQuadCurve(to: P(92, 80), control: P(90, 70))
            frontFlipper.addQuadCurve(to: P(74, 76), control: P(82, 84))
            frontFlipper.closeSubpath()
            context.fill(frontFlipper, with: .color(bodyColor))
            context.stroke(frontFlipper, with: .color(shade), lineWidth: 0.8 * s)

            // 頭（胴体と重なる）
            let headRect = R(42, 38, 42, 36)
            context.fill(Path(ellipseIn: headRect.offsetBy(dx: 0, dy: 2 * s)), with: .color(shade))
            context.fill(Path(ellipseIn: headRect), with: .color(bodyColor))

            // 口元のふっくら
            context.fill(Path(ellipseIn: R(45, 54, 22, 16)), with: .color(bodyColor))

            // 閉じた目
            let eyeInk = Color(red: 0.24, green: 0.29, blue: 0.40)
            for x in [54.0, 68.0] as [CGFloat] {
                var eye = Path()
                eye.move(to: P(x - 3.0, 54))
                eye.addQuadCurve(to: P(x + 3.0, 54), control: P(x, 54 + (sleeping ? 3.2 : 2.0)))
                context.stroke(eye, with: .color(eyeInk), style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round))
            }
            // ほっぺ
            for x in [49.0, 73.0] as [CGFloat] {
                context.fill(Path(ellipseIn: R(x - 3.2, 58, 6.4, 4.0)),
                             with: .color(Color(red: 1.0, green: 0.68, blue: 0.72).opacity(0.75)))
            }
            // 鼻
            context.fill(Path(ellipseIn: R(57.5, 58.5, 5.0, 3.4)),
                         with: .color(Color(red: 0.45, green: 0.52, blue: 0.65)))
            // ひげ
            for sign in [-1.0, 1.0] as [CGFloat] {
                var whisker = Path()
                let bx = 60 + sign * 7
                whisker.move(to: P(bx, 61))
                whisker.addLine(to: P(bx + sign * 7, 59.5))
                whisker.move(to: P(bx, 62.5))
                whisker.addLine(to: P(bx + sign * 7, 64))
                context.stroke(whisker, with: .color(eyeInk.opacity(0.35)), style: StrokeStyle(lineWidth: 0.8 * s, lineCap: .round))
            }

            // 寝息の z（枠内）
            if sleeping {
                let zColor = Color(red: 0.45, green: 0.58, blue: 0.90).opacity(0.85)
                let zs: [(String, CGFloat, CGFloat, CGFloat)] = [
                    ("z", 9, 108, 40), ("Z", 12, 121, 28), ("Z", 15, 136, 14)
                ]
                for (ch, size, x, y) in zs {
                    let text = Text(ch).font(.system(size: size * s, weight: .bold, design: .rounded)).foregroundColor(zColor)
                    context.draw(text, at: P(x, y))
                }
            }
        }
    }
}

// MARK: - パーツ

private struct GlassCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Palette.glass)
                    .background(.ultraThinMaterial.opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.07), radius: 10, x: 0, y: 4)
    }
}

private struct CapsuleButton: View {
    var title: String
    var selected: Bool = false
    var accent: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(accent ? Color.white : Palette.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent ? Palette.sky : (selected ? Palette.sky.opacity(0.22) : Palette.capsule))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(accent ? Color.clear : (selected ? Palette.sky : Palette.stroke), lineWidth: selected ? 1.4 : 0.8)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct KeyHint: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(Palette.sub)
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.capsule))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.8))
    }
}

private struct SoftToggle: View {
    var title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Palette.toggleOn)
                .disabled(disabled)
        }
    }
}

private struct SectionTitle: View {
    var title: String
    var icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.sky)
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.sub)
                .tracking(0.4)
        }
    }
}

// MARK: - パネル本体

@MainActor
struct PanelView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var updater: AppUpdater
    private let onCheckUpdate: @MainActor () -> Void
    @State private var ruleKind = 0
    @State private var ruleText = ""
    @State private var ruleLabel = ""
    @State private var includeGUI = false

    @State private var tab = 0
    @State private var addingRule = false
    @State private var showDetails = false
    @State private var showDeviceDetails = true

    init(updater: AppUpdater? = nil, onCheckUpdate: (@MainActor () -> Void)? = nil) {
        let updater = updater ?? AppUpdater()
        self.updater = updater
        self.onCheckUpdate = onCheckUpdate ?? updater.check
    }

    private var active: Bool { model.snapshot.isPreventingSleep }

    var body: some View {
        VStack(spacing: 8) {
            topBar
            tabSwitcher
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if tab == 0 {
                        heroCard
                        timeCard
                        autoSection
                    } else {
                        cleanSection
                        bluetoothSection
                        deviceSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(tab)
            if let message = model.actionMessage {
                Text(message)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.amber)
                    .lineLimit(2)
                    .padding(.horizontal, 16)
            }
            footer
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(width: 390, height: 600)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .strokeBorder(Palette.stroke, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 18, x: 0, y: 8)
        .onAppear { model.tick() }
    }

    // MARK: 上部バー

    private var topBar: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(Palette.capsule)
                    .frame(width: 26, height: 26)
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.sky)
            }
            Text("Nagi")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Spacer()
            if model.cleanActive {
                statusPill("掃除中 " + SleepEngine.formatRemaining(model.cleanRemaining), color: Palette.amber)
            } else if active {
                statusPill("スリープ防止中", color: Palette.sky)
            } else if model.autoModeEnabled {
                statusPill("自動モード", color: Palette.sky)
            }
        }
        .padding(.horizontal, 18)
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(color)
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
    }

    private var tabSwitcher: some View {
        HStack(spacing: 4) {
            tabPill("スリープ", icon: "moon.fill", index: 0)
            tabPill("デバイス", icon: "sparkles", index: 1)
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.glass))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
    }

    private func tabPill(_ title: String, icon: String, index: Int) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { tab = index }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 12.5, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(tab == index ? Palette.ink : Palette.sub)
            .padding(.horizontal, 16)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tab == index ? Palette.capsuleHover : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(tab == index ? Palette.stroke : Color.clear, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: スリープ：ヒーロー

    private var heroCard: some View {
        VStack(spacing: 4) {
            SleepIllustration(sleeping: active)
                .frame(height: 74)
                .padding(.horizontal, 8)
            if active {
                Text(SleepEngine.formatRemaining(model.snapshot.remaining(at: Date())))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                HStack(spacing: 6) {
                    Image(systemName: model.snapshot.displayMode == .keepAwake ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.sky)
                    Text(model.snapshot.displayMode == .keepAwake ? "画面も点灯したまま" : "画面は消灯できます")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.sub)
                }
                reasonList
            } else {
                Text("おやすみ前のひととき")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                Text("下の時間を選ぶと、スリープを防ぎます。")
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(Palette.sub)
            }
            if model.snapshot.autoSuppressedByPower {
                Label("AC 電源を確認できないため自動モードは待機中です", systemImage: "battery.25")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.amber)
                    .padding(.top, 4)
            }
            if let error = model.assertionError {
                Text(error)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.rose)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 8)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.glassStrong)
                .background(.ultraThinMaterial.opacity(0.3), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.stroke, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 5)
    }

    private var reasonList: some View {
        VStack(spacing: 4) {
            if model.snapshot.reasons.isEmpty {
                Text("手動タイマーで作動中")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.sub)
            } else {
                ForEach(model.snapshot.reasons) { reason in
                    HStack(spacing: 6) {
                        Image(systemName: reason.isAuto ? "gearshape.2.fill" : "hand.raised.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(reason.isAuto ? Palette.sky : Palette.amber)
                        Text(reason.label)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        if model.snapshot.reasons.count > 1, let remaining = reason.remaining(at: Date()) {
                            Text(SleepEngine.formatRemaining(remaining))
                                .font(.system(size: 11, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Palette.sub)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule))
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: スリープ：時間選択

    private var timeCard: some View {
        GlassCard(padding: 10) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    CapsuleButton(title: "15分", action: { model.startTimer(minutes: 15) })
                    CapsuleButton(title: "30分", action: { model.startTimer(minutes: 30) })
                    CapsuleButton(title: "1時間", action: { model.startTimer(minutes: 60) })
                }
                HStack(spacing: 6) {
                    CapsuleButton(title: "無期限", selected: false, action: { model.startUntilStopped() })
                    CapsuleButton(title: "カスタム", selected: showDetails, action: {
                        withAnimation(.easeInOut(duration: 0.16)) { showDetails.toggle() }
                    })
                    CapsuleButton(title: "タイマー停止", action: { model.stopManual() })
                        .disabled(!model.snapshot.reasons.contains { !$0.isAuto })
                        .opacity(model.snapshot.reasons.contains { !$0.isAuto } ? 1 : 0.45)
                }
                if showDetails {
                    HStack(spacing: 7) {
                        TextField("任意", text: Binding(get: { model.customMinutesText }, set: { model.customMinutesText = $0 }))
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.center)
                            .frame(width: 56, height: 28)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.field))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
                        Text("分")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.sub)
                        Spacer()
                        CapsuleButton(title: "この時間で開始", accent: true, action: { model.startCustomTimer() })
                            .frame(width: 132)
                    }
                }
                Divider().overlay(Palette.hairline)
                HStack(spacing: 4) {
                    Text("画面")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(Palette.sub)
                    Spacer()
                    modeChip("消灯を許可", mode: .allowSleep)
                    modeChip("点灯したまま", mode: .keepAwake)
                }
            }
        }
    }

    private func modeChip(_ title: String, mode: DisplayMode) -> some View {
        let selected = model.displayMode == mode
        return Button {
            model.setDisplayMode(mode)
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(selected ? Palette.ink : Palette.sub)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Palette.capsuleHover : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Palette.stroke : Color.clear, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    // MARK: 自動モード

    private var autoSection: some View {
        GlassCard(padding: 10) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    SectionTitle(title: "自動モード", icon: "gearshape.2.fill")
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { addingRule.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: addingRule ? "chevron.up" : "plus")
                                .font(.system(size: 9, weight: .bold))
                            Text("ルールを追加")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(Palette.sky)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.capsule))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
                SoftToggle(title: "ジョブに連動",
                           subtitle: "指定したプロセスや AI ジョブの実行中だけ作動します。",
                           isOn: Binding(get: { model.autoModeEnabled }, set: { model.setAutoMode($0) }))
                SoftToggle(title: "AC 電源に接続中のみ",
                           isOn: Binding(get: { model.autoOnlyOnAC }, set: { model.setAutoOnlyOnAC($0) }))
                if !model.autoRules.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(model.autoRules.enumerated()), id: \.element.id) { index, rule in
                            if index > 0 { Divider().overlay(Palette.hairline) }
                            HStack(alignment: .center, spacing: 8) {
                                Button {
                                    model.toggleRule(rule.id)
                                } label: {
                                    Image(systemName: rule.enabled ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 14))
                                        .foregroundStyle(rule.enabled ? Palette.sky : Palette.sub.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(rule.displayLabel)
                                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(Palette.ink)
                                    Text(ruleSubtitle(rule))
                                        .font(.system(size: 10.5, design: .rounded))
                                        .foregroundStyle(Palette.sub)
                                }
                                Spacer()
                                Button {
                                    model.removeRule(rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Palette.sub)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.capsule.opacity(0.6)))
                }

                if addingRule {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Picker("", selection: $ruleKind) {
                                Text("プロセス名").tag(0)
                                Text("コマンドに含む").tag(1)
                                Text("PID").tag(2)
                            }
                            .labelsHidden()
                            .frame(width: 126)
                            TextField(ruleKind == 2 ? "例: 12345" : (ruleKind == 0 ? "例: ffmpeg" : "例: codex exec"), text: $ruleText)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .rounded))
                        }
                        HStack(spacing: 6) {
                            TextField("表示名（任意）", text: $ruleLabel)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .rounded))
                            if ruleKind != 2 {
                                Toggle("GUIも対象", isOn: $includeGUI)
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundStyle(Palette.sub)
                            }
                            Button("追加") { addRule() }
                                .buttonStyle(.borderedProminent)
                                .tint(Palette.sky)
                                .controlSize(.small)
                                .disabled(ruleText.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        Text("PID は存在する間ずっと有効です。AI ジョブは nagi-job run で実行できます。")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(Palette.sub)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule.opacity(0.5)))
                }
            }
        }
    }

    private func ruleSubtitle(_ rule: AutoRule) -> String {
        switch rule.kind {
        case .processName: return rule.includeGUI ? "プロセス名一致・GUIも対象" : "プロセス名一致・CLIのみ"
        case .commandContains: return rule.includeGUI ? "コマンド一致・GUIも対象" : "コマンド一致・CLIのみ"
        case .pid: return "指定 PID が存在する間"
        }
    }

    private func addRule() {
        let text = ruleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        switch ruleKind {
        case 0: model.addRule(kind: .processName(text), label: ruleLabel, includeGUI: includeGUI)
        case 1: model.addRule(kind: .commandContains(text), label: ruleLabel, includeGUI: includeGUI)
        default:
            guard let pid = Int32(text), pid > 0 else {
                model.actionMessage = "PID は正の整数で入力してください。"
                return
            }
            model.addRule(kind: .pid(pid), label: ruleLabel, includeGUI: true)
        }
        ruleText = ""
        ruleLabel = ""
        addingRule = false
    }

    // MARK: デバイス：掃除モード

    private var cleanSection: some View {
        GlassCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Palette.sky.opacity(0.14)).frame(width: 34, height: 34)
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.sky)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("掃除モード")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.ink)
                        Text("キー・クリック・スクロールを一時停止します。")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(Palette.sub)
                    }
                    Spacer()
                    if model.cleanActive {
                        Text(SleepEngine.formatRemaining(model.cleanRemaining))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Palette.amber)
                    }
                }
                if model.cleanActive {
                    HStack(spacing: 5) {
                        Text("緊急解除")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(Palette.sub)
                        KeyHint(text: "⌃")
                        KeyHint(text: "⌥")
                        KeyHint(text: "⌘")
                        KeyHint(text: "Esc")
                        Spacer()
                    }
                    Text("タイマー終了で自動復帰します。")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.sub)
                } else {
                    HStack(spacing: 6) {
                        ForEach([TimeInterval(30), 60, 180, 300], id: \.self) { seconds in
                            let label: String = seconds == 30 ? "30秒" : "\(Int(seconds / 60))分"
                            CapsuleButton(title: label, selected: model.cleanDuration == seconds) {
                                model.setCleanDuration(seconds)
                            }
                            .overlay(alignment: .topTrailing) {
                                if model.cleanDuration == seconds {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Palette.sky)
                                        .background(Circle().fill(Color.white.opacity(0.9)).frame(width: 9, height: 9))
                                        .offset(x: 3, y: -3)
                                }
                            }
                            .disabled(model.cleanActive)
                        }
                    }
                    HStack(spacing: 8) {
                        Text("緊急解除")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.sub)
                        KeyHint(text: "⌃")
                        KeyHint(text: "⌥")
                        KeyHint(text: "⌘")
                        KeyHint(text: "Esc")
                        Spacer()
                        Button("掃除モード開始") { model.startClean() }
                            .buttonStyle(.borderedProminent)
                            .tint(Palette.sky)
                            .controlSize(.small)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .disabled(!model.permissionGranted)
                    }
                }
                if !model.permissionGranted {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("開始するにはアクセシビリティの許可が必要です。")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.amber)
                        Button("アクセシビリティ設定を開く") { model.openAccessibilitySettings() }
                            .buttonStyle(.link)
                            .font(.system(size: 11, design: .rounded))
                    }
                }
                if let message = model.cleanMessage {
                    Text(message)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.sub)
                }
            }
        }
    }

    // MARK: デバイス：音声・画面・ディスク

    private var deviceSection: some View {
        GlassCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { showDeviceDetails.toggle() }
                } label: {
                    HStack {
                        SectionTitle(title: "音声・画面・ディスク", icon: "slider.horizontal.3")
                        Spacer()
                        Image(systemName: showDeviceDetails ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.sub)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showDeviceDetails {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Palette.sky)
                        .frame(width: 20)
                    Text("音声出力")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Picker("", selection: Binding(get: { model.currentOutput ?? 0 }, set: { model.selectOutput($0) })) {
                        ForEach(model.audioOutputs) { device in
                            Text(device.name).tag(device.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                    .onAppear { model.refreshAudio() }
                }

                Divider().overlay(Palette.hairline)

                HStack(spacing: 10) {
                    Image(systemName: "mic")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Palette.sky)
                        .frame(width: 20)
                    Text("マイク")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    if let muted = model.micMuted {
                        Toggle(muted ? "ミュート中" : "ミュート", isOn: Binding(get: { muted }, set: { model.setMicMuted($0) }))
                            .toggleStyle(.switch)
                            .tint(Palette.sky)
                            .controlSize(.mini)
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(Palette.sub)
                    } else {
                        Text("未対応の入力機器")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.sub)
                    }
                }

                Divider().overlay(Palette.hairline)

                HStack(spacing: 10) {
                    Image(systemName: "display")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Palette.sky)
                        .frame(width: 20)
                    Text("画面")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Button {
                        model.turnDisplayOff()
                    } label: {
                        Label("画面だけオフ", systemImage: "moon.fill")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }

                Divider().overlay(Palette.hairline)

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 10) {
                        Image(systemName: "externaldrive")
                            .font(.system(size: 13, weight: .light))
                            .foregroundStyle(Palette.sky)
                            .frame(width: 20)
                        Text("外付けディスク")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Button {
                            model.refreshVolumes()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Palette.sub)
                        }
                        .buttonStyle(.plain)
                    }
                    if model.volumes.isEmpty {
                        Text("取り出せる外付けボリュームはありません。")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(Palette.sub)
                            .padding(.leading, 30)
                    } else {
                        ForEach(model.volumes) { volume in
                            HStack(spacing: 8) {
                                Text(volume.name)
                                    .font(.system(size: 12.5, design: .rounded))
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    model.eject(volume)
                                } label: {
                                    Text("取り出す")
                                        .font(.system(size: 11, weight: .medium, design: .rounded))
                                        .foregroundStyle(Palette.sky)
                                        .padding(.horizontal, 9)
                                        .frame(height: 24)
                                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.leading, 30)
                        }
                    }
                }
                }
            }
        }
    }

    // MARK: Bluetooth

    private var bluetoothSection: some View {
        GlassCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Palette.sky)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bluetooth")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.ink)
                        Text(model.bluetoothStatus)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(model.bluetoothAvailable ? Palette.sub : Palette.amber)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { model.bluetoothEnabled }, set: { model.setBluetoothEnabled($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(Palette.toggleOn)
                        .disabled(!model.bluetoothAvailable && !model.bluetoothEnabled)
                }
                Text(model.bluetoothAvailable
                     ? "スリープ前にオフ、復帰時に元へ戻します。キーボードやマウスはスリープ中に使えません。"
                     : "キーボードやマウスはスリープ中に使えません。blueutil 導入後に再起動で有効になります。")
                    .font(.system(size: 10.5, design: .rounded))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: フッター

    private var footer: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Button(updater.status) { onCheckUpdate() }
                    .buttonStyle(.link)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .disabled(updater.isBusy)
                Text("Nagi \(updater.version)")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(Palette.sub)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                model.stopAll()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stop.fill").font(.system(size: 10, weight: .bold))
                    Text("すべて停止")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Palette.rose)
                .frame(width: 132)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.rose.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!model.autoModeEnabled && !model.snapshot.isPreventingSleep && !model.cleanActive)
            .opacity((!model.autoModeEnabled && !model.snapshot.isPreventingSleep && !model.cleanActive) ? 0.4 : 1)

            Button {
                NSApp.terminate(nil)
            } label: {
                Text("終了")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.sub)
                    .frame(width: 72, height: 34)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.capsule.opacity(0.7)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
    }
}
