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
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: 29)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(selected ? Palette.sky.opacity(0.22) : Palette.capsule)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selected ? Palette.sky : Palette.stroke, lineWidth: selected ? 1.2 : 0.8)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PanelHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
struct PanelView: View {
    static let width: CGFloat = 390
    @EnvironmentObject var model: AppModel
    @ObservedObject var updater: AppUpdater
    var onCheckUpdate: () -> Void
    var onResize: (CGFloat) -> Void = { _ in }
    @State private var showsCustom = false
    @FocusState private var customFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            header
            sleepCard
            controls
            footer
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: PanelHeight.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(PanelHeight.self, perform: onResize)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Palette.stroke, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.skyDeep)
                .frame(width: 27, height: 27)
                .background(Palette.capsule, in: Circle())
                .accessibilityHidden(true)
            Text("Nagi")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)
            Spacer()
            Text(updater.version)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.sub)
                .monospacedDigit()
        }
        .padding(.horizontal, 5)
    }

    private var sleepCard: some View {
        GlassCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("スリープ防止")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.ink)
                        if model.session.isActive {
                            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                                Text(model.session.remainingLabel(at: timeline.date))
                                    .font(.system(size: 29, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.skyDeep)
                                    .accessibilityLabel("残り時間 \(model.session.remainingLabel(at: timeline.date))")
                            }
                        } else {
                            Text("時間を選んで開始")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.sub)
                        }
                    }
                    Spacer(minLength: 0)
                    SleepIllustration(sleeping: model.session.isActive)
                        .frame(width: 162, height: 83)
                        .accessibilityHidden(true)
                }
                .padding(.leading, 4)

                HStack(spacing: 6) {
                    CapsuleButton(title: "15分") { startPreset(15) }
                    CapsuleButton(title: "30分") { startPreset(30) }
                    CapsuleButton(title: "1時間") { startPreset(60) }
                }
                HStack(spacing: 6) {
                    CapsuleButton(title: "無期限", selected: model.session == .indefinite) {
                        showsCustom = false
                        model.setSession(.indefinite)
                    }
                    CapsuleButton(title: "カスタム", selected: showsCustom) {
                        showsCustom.toggle()
                        customFocused = showsCustom
                    }
                    CapsuleButton(title: "停止") { model.setSession(.off) }
                        .disabled(!model.session.isActive)
                        .opacity(model.session.isActive ? 1 : 0.52)
                }

                if showsCustom { customTimer }
                if let error = model.assertionError { message(error) }

                Divider().overlay(Palette.hairline)
                HStack(spacing: 5) {
                    Label("画面", systemImage: "display")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.sub)
                    Spacer()
                    displayOption("消灯を許可", mode: .allowSleep)
                    displayOption("点灯を維持", mode: .keepAwake)
                }
            }
        }
    }

    private func startPreset(_ minutes: Double) {
        showsCustom = false
        model.startTimer(minutes: minutes)
    }

    private var customTimer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                TextField("分", text: $model.customMinutesText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .frame(width: 62, height: 29)
                    .background(Palette.field, in: Capsule())
                    .overlay(Capsule().strokeBorder(Palette.stroke, lineWidth: 0.8).allowsHitTesting(false))
                    .accessibilityLabel("任意時間（分）")
                    .focused($customFocused)
                    .onSubmit(startCustom)
                Text("分")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.sub)
                Spacer()
                CapsuleButton(title: "この時間で開始", selected: true, action: startCustom)
                    .frame(width: 130)
            }
            if let error = model.timerError { message(error) }
        }
    }

    private func startCustom() {
        if model.startCustomTimer() { showsCustom = false }
    }

    private func displayOption(_ title: String, mode: DisplayMode) -> some View {
        let selected = model.displayMode == mode
        return Button {
            model.setDisplayMode(mode)
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(selected ? Palette.ink : Palette.sub)
                .padding(.horizontal, 9)
                .frame(height: 23)
                .background(selected ? Palette.capsuleHover : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var controls: some View {
        GlassCard(padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                Toggle(isOn: Binding(get: { model.cleanMode == .active }, set: { model.setCleaning($0) })) {
                    controlLabel(
                        "掃除モード",
                        detail: model.cleanMode == .active ? "緊急解除  ⌃ ⌥ ⌘ Esc" : "キーボード入力を一時停止",
                        icon: "sparkles"
                    )
                }
                .toggleStyle(.switch)
                .tint(Palette.toggleOn)
                .disabled(!model.permissionGranted && model.cleanMode == .inactive)

                if !model.permissionGranted {
                    HStack(spacing: 6) {
                        Text("アクセシビリティの許可が必要です。")
                            .foregroundStyle(Palette.sub)
                        Button("設定を開く") { AccessibilityPermissionGuide.shared.openSettings() }
                            .buttonStyle(.link)
                    }
                    .font(.system(size: 11, design: .rounded))
                    .padding(.leading, 37)
                }
                if let error = model.cleanError { message(error).padding(.leading, 37) }

                Divider().overlay(Palette.hairline)
                Toggle(isOn: Binding(get: { model.bluetoothEnabled }, set: { model.setBluetoothEnabled($0) })) {
                    controlLabel(
                        "Bluetooth",
                        detail: model.bluetoothAvailable ? "スリープ中だけ一時オフ" : "この Mac では利用できません",
                        icon: "antenna.radiowaves.left.and.right"
                    )
                }
                .toggleStyle(.switch)
                .tint(Palette.toggleOn)
                .disabled(!model.bluetoothAvailable)
                .help("スリープ中は Bluetooth キーボードやマウスを使えません。")

                if let notice = model.bluetoothPermissionNotice { message(notice).padding(.leading, 37) }
                if let error = model.bluetoothError { message(error).padding(.leading, 37) }
            }
        }
    }

    private func controlLabel(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.skyDeep)
                .frame(width: 29, height: 29)
                .background(Palette.capsule, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                Text(detail)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.sub)
            }
            Spacer(minLength: 0)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(Palette.rose)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var footer: some View {
        HStack {
            Button(updater.status, action: onCheckUpdate)
                .buttonStyle(.link)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .disabled(updater.isBusy)
            Spacer()
            Button {
                NSApp.terminate(nil)
            } label: {
                Text("終了")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 13)
                    .frame(height: 23)
                    .background(Palette.capsule, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 5)
    }
}
