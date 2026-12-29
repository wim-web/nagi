import Foundation

/// アプリに同梱したオフライン自己診断。システム設定や入力を一切操作せず純粋ロジックだけを検証する。
public enum SelfTest {
    public struct Result {
        public let passed: Int
        public let failed: Int
        public let lines: [String]
    }

    public static func runAll() -> Result {
        var passed = 0
        var failed = 0
        var lines: [String] = []

        func check(_ name: String, _ condition: Bool) {
            if condition {
                passed += 1
                lines.append("PASS  \(name)")
            } else {
                failed += 1
                lines.append("FAIL  \(name)")
            }
        }

        let t0 = Date(timeIntervalSince1970: 1_800_000_000)

        // 1. タイマー
        var engine = SleepEngine()
        engine.startManual(duration: 15 * 60, now: t0)
        var snap = engine.tick(now: t0.addingTimeInterval(10), power: .ac, processes: [], leases: [])
        check("15分タイマー開始で防止中", snap.isPreventingSleep && snap.assertion == .systemOnly)
        check("残り時間は約14分50秒", abs((snap.remaining(at: t0.addingTimeInterval(10)) ?? 0) - 890) < 0.01)
        snap = engine.tick(now: t0.addingTimeInterval(15 * 60 + 1), power: .ac, processes: [], leases: [])
        check("タイマー時間切れで自動解除", !snap.isPreventingSleep && snap.assertion == .none && snap.reasons.isEmpty)

        // 2. 画面モード
        engine.setDisplayMode(.keepAwake)
        engine.startManual(duration: nil, now: t0)
        snap = engine.tick(now: t0.addingTimeInterval(5), power: .ac, processes: [], leases: [])
        check("画面も点ける設定は systemAndDisplay", snap.assertion == .systemAndDisplay)
        check("手動停止までは無期限", snap.remaining(at: t0.addingTimeInterval(5)) == nil)
        engine.setDisplayMode(.allowSleep)
        snap = engine.tick(now: t0.addingTimeInterval(6), power: .ac, processes: [], leases: [])
        check("画面は消えてよい設定は systemOnly", snap.assertion == .systemOnly)
        engine.stopManual()
        snap = engine.tick(now: t0.addingTimeInterval(7), power: .ac, processes: [], leases: [])
        check("手動停止で解除", !snap.isPreventingSleep)

        // 3. 自動モード（明示有効化・GUI 除外・電源条件）
        let procs = [
            ProcessInfoLite(pid: 100, executablePath: "/opt/homebrew/bin/ffmpeg", command: "ffmpeg -i in.mp4 out.mp4"),
            ProcessInfoLite(pid: 200, executablePath: "/Applications/Codex.app/Contents/MacOS/Codex", command: "/Applications/Codex.app/Contents/MacOS/Codex --type=renderer"),
            ProcessInfoLite(pid: 300, executablePath: "/usr/local/bin/node", command: "node ./bin/codex exec task"),
        ]
        engine = SleepEngine()
        engine.setRules([
            AutoRule(id: "r1", kind: .processName("ffmpeg"), label: "エンコード"),
            AutoRule(id: "r2", kind: .processName("Codex"), label: "Codex GUI"),
            AutoRule(id: "r3", kind: .commandContains("codex exec"), label: "Codex CLI"),
            AutoRule(id: "r4", kind: .pid(999), label: "存在しないPID"),
        ])
        snap = engine.tick(now: t0, power: .ac, processes: procs, leases: [])
        check("自動モード無効なら一致しても防止しない", !snap.isPreventingSleep)

        engine.setAutoMode(true)
        snap = engine.tick(now: t0, power: .ac, processes: procs, leases: [])
        check("自動モード有効で ffmpeg と codex exec が理由になる", snap.isPreventingSleep && snap.reasons.count == 2)
        check("常駐 GUI の Codex.app は forever 扱いしない", !snap.reasons.contains { $0.label.contains("Codex GUI") })
        check("存在しない PID は一致しない", !snap.reasons.contains { $0.id == "rule:r4" })

        // 常駐 GUI のみの環境では作動しない
        var guiOnlyEngine = SleepEngine()
        guiOnlyEngine.setRules([AutoRule(id: "g", kind: .processName("Codex"), label: "Codex GUI")])
        guiOnlyEngine.setAutoMode(true)
        let guiSnap = guiOnlyEngine.tick(now: t0, power: .ac, processes: [procs[1]], leases: [])
        check("GUI のみでは自動モードが作動しない", !guiSnap.isPreventingSleep)

        // バッテリー抑制と手動の共存
        engine.startManual(duration: 30 * 60, now: t0)
        snap = engine.tick(now: t0.addingTimeInterval(60), power: .battery, processes: procs, leases: [])
        check("バッテリー時は自動理由だけ抑制され手動は継続", snap.isPreventingSleep && snap.reasons.count == 1 && snap.reasons[0].id == "manual" && snap.autoSuppressedByPower)
        snap = engine.tick(now: t0.addingTimeInterval(120), power: .ac, processes: procs, leases: [])
        check("AC に戻ると自動理由が復帰し手動と共存", snap.reasons.count == 3 && snap.isPreventingSleep)

        // 手動タイマー切れでも自動が残れば防止継続、プロセス終了で解除
        snap = engine.tick(now: t0.addingTimeInterval(30 * 60 + 1), power: .ac, processes: procs, leases: [])
        check("手動タイマー切れでも自動理由が残れば継続", snap.isPreventingSleep && snap.reasons.count == 2 && !snap.reasons.contains { $0.id == "manual" })
        snap = engine.tick(now: t0.addingTimeInterval(30 * 60 + 2), power: .ac, processes: [procs[1]], leases: [])
        check("対象プロセス終了で自動理由が消え解除", !snap.isPreventingSleep && snap.assertion == .none)

        // AC 限定をオフにするとバッテリーでも作動
        engine.setAutoOnlyOnAC(false)
        snap = engine.tick(now: t0.addingTimeInterval(30 * 60 + 3), power: .battery, processes: procs, leases: [])
        check("AC 限定オフならバッテリーでも自動作動", snap.isPreventingSleep && snap.reasons.count == 2)

        // 自動モードを無効にすると自動理由が消える
        engine.setAutoMode(false)
        snap = engine.tick(now: t0.addingTimeInterval(30 * 60 + 4), power: .ac, processes: procs, leases: [])
        check("自動モード無効化で自動理由が消える", !snap.isPreventingSleep)

        // 4. AI エージェントジョブのリース
        let lease1 = AgentJobLease(id: "job-a", label: "codex", expiresAt: t0.addingTimeInterval(600), createdAt: t0)
        let lease2 = AgentJobLease(id: "job-b", label: "claude", expiresAt: t0.addingTimeInterval(-1), createdAt: t0.addingTimeInterval(-100))
        var jobEngine = SleepEngine()
        jobEngine.setAutoMode(true)
        snap = jobEngine.tick(now: t0.addingTimeInterval(10), power: .ac, processes: [], leases: [lease1, lease2])
        check("期限内の AI ジョブだけが理由になる", snap.isPreventingSleep && snap.reasons.count == 1 && snap.reasons[0].id == "job:job-a")
        check("AI ジョブの残り時間は期限から計算", abs((snap.remaining(at: t0.addingTimeInterval(10)) ?? 0) - 590) < 0.01)
        snap = jobEngine.tick(now: t0.addingTimeInterval(601), power: .ac, processes: [], leases: [lease1])
        check("AI ジョブの期限切れで解除", !snap.isPreventingSleep)
        snap = jobEngine.tick(now: t0.addingTimeInterval(602), power: .battery, processes: [], leases: [lease1])
        check("バッテリー時は AI ジョブも抑制", !snap.isPreventingSleep)

        // 5. 掃除モード
        var clean = CleanMode(duration: 60)
        check("権限不足では掃除モードを開始しない", clean.start(now: t0, permitted: false) == .needsPermission && !clean.isActive)
        check("権限があれば開始", clean.start(now: t0, permitted: true) == .started && clean.isActive)
        check("作動中の二重開始は無視", clean.start(now: t0.addingTimeInterval(1), permitted: true) == .alreadyActive)
        check("残り時間表示", abs(clean.remaining(at: t0.addingTimeInterval(20)) - 40) < 0.01)
        check("時間内は継続", clean.tick(now: t0.addingTimeInterval(59)) == false && clean.isActive)
        check("時間切れで自動復帰", clean.tick(now: t0.addingTimeInterval(60)) == true && !clean.isActive)
        _ = clean.start(now: t0, permitted: true)
        clean.stop()
        check("緊急解除で即時終了", !clean.isActive && clean.remaining(at: t0) == 0)

        // 6. Bluetooth 復元判定
        var bt = BluetoothRestoreLogic()
        check("既定は無効で何もしない", !bt.willSleep(currentlyOn: true) && !bt.poweredOffByUs)
        bt = BluetoothRestoreLogic(enabled: true)
        check("元からオフならオフにしない", !bt.willSleep(currentlyOn: false) && !bt.poweredOffByUs)
        check("元からオフなら再開時もオンにしない", !bt.didWake())
        check("元からオンならオフにする", bt.willSleep(currentlyOn: true) && bt.poweredOffByUs)
        check("二重オフはしない", !bt.willSleep(currentlyOn: true))
        check("再開時に元のオンへ戻す", bt.didWake() && !bt.poweredOffByUs)
        check("戻した後に再度オフへ", bt.willSleep(currentlyOn: true))
        check("アプリ終了時に元へ戻す", bt.appWillTerminate() && !bt.poweredOffByUs)
        check("終了時の二重復帰はしない", !bt.appWillTerminate())
        _ = bt.willSleep(currentlyOn: true)
        check("設定を無効化したら元へ戻す", bt.setEnabled(false) && !bt.poweredOffByUs && !bt.enabled)
        check("無効化後は何もしない", !bt.willSleep(currentlyOn: true))

        // 7. 入力解析・blueutil 解析・リース JSON
        let parsed = PSOutputParser.parse("""
          100 /opt/homebrew/bin/ffmpeg -i in.mp4 out.mp4
          200 /Applications/Visual Studio Code.app/Contents/MacOS/Electron --foo
          300 /usr/local/bin/node ./bin/codex exec task
        """)
        check("ps 出力の解析", parsed.count == 3 && parsed[0].name == "ffmpeg" && parsed[1].isGUIApp && !parsed[0].isGUIApp && parsed[2].command.contains("codex exec"))
        check("blueutil の出力解析", Blueutil.parsePower("1\n") == true && Blueutil.parsePower("0") == false && Blueutil.parsePower("error") == nil)
        let encoded = AgentJobStore.encode(lease1)!
        let decoded = AgentJobStore.decode(encoded)
        check("ジョブリースの JSON 往復", decoded?.id == "job-a" && decoded?.label == "codex")
        check("不正なリース JSON は無視", AgentJobStore.decode(Data("not json".utf8)) == nil)

        return Result(passed: passed, failed: failed, lines: lines)
    }
}
