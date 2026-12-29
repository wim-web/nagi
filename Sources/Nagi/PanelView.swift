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

private struct SealIllustration: View {
    let icon: MenuBarStatus.Icon

    var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                NagiArtwork(context: cg).panel(in: size, awake: icon.isAwake, cleaning: icon.isCleaning)
            }
        }
        .accessibilityHidden(true)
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

    private var mascot: MenuBarStatus.Icon {
        MenuBarStatus.Icon(session: model.session, cleanMode: model.cleanMode)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: mascot.image)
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
                    SealIllustration(icon: mascot)
                        .frame(width: 162, height: 83)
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
