import XCTest
@testable import NagiCore

final class SleepEngineTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testManualTimerExpires() {
        var e = SleepEngine()
        e.startManual(duration: 15 * 60, now: t0)
        var s = e.tick(now: t0.addingTimeInterval(1), power: .ac, processes: [], leases: [])
        XCTAssertTrue(s.isPreventingSleep)
        XCTAssertEqual(s.assertion, .systemOnly)
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(1))!, 899, accuracy: 0.001)
        s = e.tick(now: t0.addingTimeInterval(900), power: .ac, processes: [], leases: [])
        XCTAssertFalse(s.isPreventingSleep)
        XCTAssertEqual(s.assertion, .none)
    }

    func testDisplayModeChangesAssertion() {
        var e = SleepEngine()
        e.startManual(duration: 60, now: t0)
        e.setDisplayMode(.keepAwake)
        XCTAssertEqual(e.tick(now: t0, power: .ac, processes: [], leases: []).assertion, .systemAndDisplay)
        e.setDisplayMode(.allowSleep)
        XCTAssertEqual(e.tick(now: t0, power: .ac, processes: [], leases: []).assertion, .systemOnly)
    }

    func testManualUntilStoppedAndStop() {
        var e = SleepEngine()
        e.startManual(duration: nil, now: t0)
        var s = e.tick(now: t0.addingTimeInterval(86_400), power: .ac, processes: [], leases: [])
        XCTAssertTrue(s.isPreventingSleep)
        XCTAssertNil(s.nearestExpiry)
        e.stopManual()
        s = e.tick(now: t0.addingTimeInterval(86_401), power: .ac, processes: [], leases: [])
        XCTAssertFalse(s.isPreventingSleep)
    }

    func testManualTimerReplacement() {
        var e = SleepEngine()
        e.startManual(duration: 900, now: t0)
        e.startManual(duration: 3600, now: t0.addingTimeInterval(10))
        let s = e.tick(now: t0.addingTimeInterval(20), power: .ac, processes: [], leases: [])
        XCTAssertEqual(s.reasons.count, 1)
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(20))!, 3590, accuracy: 0.001)
    }

    private func sampleProcesses() -> [ProcessInfoLite] {
        [
            ProcessInfoLite(pid: 100, executablePath: "/opt/homebrew/bin/ffmpeg", command: "ffmpeg -i a out"),
            ProcessInfoLite(pid: 200, executablePath: "/Applications/Codex.app/Contents/MacOS/Codex", command: "/Applications/Codex.app/Contents/MacOS/Codex --renderer"),
            ProcessInfoLite(pid: 300, executablePath: "/usr/local/bin/node", command: "node ./bin/codex exec job"),
        ]
    }

    func testAutoModeRequiresExplicitEnable() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "a", kind: .processName("ffmpeg"))])
        var s = e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertFalse(s.isPreventingSleep)
        e.setAutoMode(true)
        s = e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertTrue(s.isPreventingSleep)
        e.setAutoMode(false)
        s = e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertFalse(s.isPreventingSleep)
    }

    func testResidentGUIIsNotTreatedAsWorking() {
        var e = SleepEngine()
        e.setRules([
            AutoRule(id: "g", kind: .processName("Codex")),
            AutoRule(id: "g2", kind: .commandContains("Codex")),
        ])
        e.setAutoMode(true)
        let guiOnly = [sampleProcesses()[1]]
        let s = e.tick(now: t0, power: .ac, processes: guiOnly, leases: [])
        XCTAssertFalse(s.isPreventingSleep)
    }

    func testIncludeGUIOptionAllowsExplicitGUIMatch() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "g", kind: .processName("codex"), includeGUI: true)])
        e.setAutoMode(true)
        let s = e.tick(now: t0, power: .ac, processes: [sampleProcesses()[1]], leases: [])
        XCTAssertTrue(s.isPreventingSleep)
    }

    func testProcessNameCommandAndPIDRules() {
        var e = SleepEngine()
        e.setRules([
            AutoRule(id: "name", kind: .processName("ffmpeg")),
            AutoRule(id: "cmd", kind: .commandContains("codex exec")),
            AutoRule(id: "pid", kind: .pid(300)),
            AutoRule(id: "missing", kind: .pid(999)),
        ])
        e.setAutoMode(true)
        let s = e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertEqual(Set(s.reasons.map(\.id)), ["rule:name", "rule:cmd", "rule:pid"])
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(1), power: .ac, processes: [sampleProcesses()[0]], leases: []).reasons.map(\.id), ["rule:name"])
        XCTAssertFalse(e.tick(now: t0.addingTimeInterval(2), power: .ac, processes: [sampleProcesses()[1]], leases: []).isPreventingSleep)
    }

    func testProcessEndReleasesAutoReasonAndPreservesStartedAt() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "name", kind: .processName("ffmpeg"))])
        e.setAutoMode(true)
        let first = e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertEqual(first.reasons[0].startedAt, t0)
        let second = e.tick(now: t0.addingTimeInterval(100), power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertEqual(second.reasons[0].startedAt, t0)
        let ended = e.tick(now: t0.addingTimeInterval(101), power: .ac, processes: [], leases: [])
        XCTAssertFalse(ended.isPreventingSleep)
    }

    func testBatterySuppressesAutoButKeepsManual() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "name", kind: .processName("ffmpeg"))])
        e.setAutoMode(true)
        e.setAutoOnlyOnAC(true)
        e.startManual(duration: 1800, now: t0)
        var s = e.tick(now: t0.addingTimeInterval(10), power: .battery, processes: sampleProcesses(), leases: [])
        XCTAssertTrue(s.isPreventingSleep)
        XCTAssertEqual(s.reasons.map(\.id), ["manual"])
        XCTAssertTrue(s.autoSuppressedByPower)
        s = e.tick(now: t0.addingTimeInterval(20), power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertEqual(Set(s.reasons.map(\.id)), ["manual", "rule:name"])
        XCTAssertFalse(s.autoSuppressedByPower)
    }

    func testACOnlyDisabledAllowsBattery() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "name", kind: .processName("ffmpeg"))])
        e.setAutoMode(true)
        e.setAutoOnlyOnAC(false)
        let s = e.tick(now: t0, power: .battery, processes: sampleProcesses(), leases: [])
        XCTAssertTrue(s.isPreventingSleep)
        XCTAssertFalse(s.autoSuppressedByPower)
    }

    func testManualTimerExpiresWhileAutoContinues() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "name", kind: .processName("ffmpeg"))])
        e.setAutoMode(true)
        e.startManual(duration: 60, now: t0)
        var s = e.tick(now: t0.addingTimeInterval(61), power: .ac, processes: sampleProcesses(), leases: [])
        XCTAssertEqual(s.reasons.map(\.id), ["rule:name"])
        XCTAssertTrue(s.isPreventingSleep)
        s = e.tick(now: t0.addingTimeInterval(62), power: .ac, processes: [], leases: [])
        XCTAssertFalse(s.isPreventingSleep)
    }

    func testStopAllClearsEverything() {
        var e = SleepEngine()
        e.setRules([AutoRule(id: "name", kind: .processName("ffmpeg"))])
        e.setAutoMode(true)
        e.startManual(duration: nil, now: t0)
        e.tick(now: t0, power: .ac, processes: sampleProcesses(), leases: [])
        e.stopAll()
        let s = e.snapshot()
        XCTAssertFalse(s.isPreventingSleep)
        XCTAssertTrue(s.reasons.isEmpty)
    }

    func testOnlyConfirmedACCanStartAutomaticJob() {
        let now = Date(timeIntervalSince1970: 1900000000)
        let job = AgentJobLease(id: "build", label: "test", expiresAt: now.addingTimeInterval(30))
        var engine = SleepEngine()
        engine.setAutoMode(true)
        let state = engine.tick(now: now, power: .unknown, processes: [], leases: [job])
        XCTAssertEqual(state.assertion, .none)
        XCTAssertTrue(state.autoSuppressedByPower)
    }

    func testRepeatedJobIdUsesLastExpiryAcrossTicks() {
        let now = Date(timeIntervalSince1970: 1900000000)
        let first = AgentJobLease(id: "build", label: "test", expiresAt: now.addingTimeInterval(30))
        let renewal = AgentJobLease(id: first.id, label: "test", expiresAt: now.addingTimeInterval(60))
        var engine = SleepEngine()
        engine.setAutoMode(true)
        for pair in [[first, renewal], [renewal, first]] {
            let state = engine.tick(now: now, power: .ac, processes: [], leases: pair)
            XCTAssertEqual(state.reasons.count, 1)
            XCTAssertEqual(state.nearestExpiry, renewal.expiresAt)
        }
    }

    func testAgentJobLeases() {
        var e = SleepEngine()
        e.setAutoMode(true)
        let active = AgentJobLease(id: "a", label: "codex", expiresAt: t0.addingTimeInterval(600), createdAt: t0)
        let expired = AgentJobLease(id: "b", label: "claude", expiresAt: t0.addingTimeInterval(-1))
        var s = e.tick(now: t0.addingTimeInterval(5), power: .ac, processes: [], leases: [active, expired])
        XCTAssertEqual(s.reasons.map(\.id), ["job:a"])
        XCTAssertEqual(s.reasons[0].kind, .agentJob)
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(5))!, 595, accuracy: 0.001)
        s = e.tick(now: t0.addingTimeInterval(600), power: .ac, processes: [], leases: [active])
        XCTAssertFalse(s.isPreventingSleep)
    }

    func testAgentJobSuppressedByBattery() {
        var e = SleepEngine()
        e.setAutoMode(true)
        let active = AgentJobLease(id: "a", label: "codex", expiresAt: t0.addingTimeInterval(600))
        let s = e.tick(now: t0, power: .battery, processes: [], leases: [active])
        XCTAssertFalse(s.isPreventingSleep)
        XCTAssertTrue(s.autoSuppressedByPower)
    }

    func testAgentJobStoreLoadsOnlyActiveValidLeases() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nagi-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try AgentJobStore.encode(AgentJobLease(id: "ok", label: "codex", expiresAt: now.addingTimeInterval(60), createdAt: now))!.write(to: dir.appendingPathComponent("ok.json"))
        try AgentJobStore.encode(AgentJobLease(id: "old", label: "old", expiresAt: now.addingTimeInterval(-60)))!.write(to: dir.appendingPathComponent("old.json"))
        try Data("broken".utf8).write(to: dir.appendingPathComponent("broken.json"))
        try Data("{}".utf8).write(to: dir.appendingPathComponent("ignore.txt"))
        let leases = AgentJobStore.loadActive(from: dir, now: now)
        XCTAssertEqual(leases.map(\.id), ["ok"])
    }
}

final class CleanModeTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testNeedsPermission() {
        var c = CleanMode(duration: 300)
        XCTAssertEqual(c.start(now: t0, permitted: false), .needsPermission)
        XCTAssertFalse(c.isActive)
        XCTAssertEqual(c.tick(now: t0.addingTimeInterval(10)), false)
    }

    func testAutoRestoreOnExpiry() {
        var c = CleanMode(duration: 300)
        XCTAssertEqual(c.start(now: t0, permitted: true), .started)
        XCTAssertEqual(c.start(now: t0.addingTimeInterval(1), permitted: true), .alreadyActive)
        XCTAssertEqual(c.remaining(at: t0.addingTimeInterval(100)), 200, accuracy: 0.001)
        XCTAssertFalse(c.tick(now: t0.addingTimeInterval(299)))
        XCTAssertTrue(c.isActive)
        XCTAssertTrue(c.tick(now: t0.addingTimeInterval(300)))
        XCTAssertFalse(c.isActive)
        XCTAssertEqual(c.remaining(at: t0.addingTimeInterval(300)), 0)
    }

    func testEmergencyStop() {
        var c = CleanMode(duration: 600)
        c.start(now: t0, permitted: true)
        c.stop()
        XCTAssertFalse(c.isActive)
        XCTAssertEqual(c.tick(now: t0.addingTimeInterval(1)), false)
    }

    func testRestartAfterExpiry() {
        var c = CleanMode(duration: 60)
        c.start(now: t0, permitted: true)
        _ = c.tick(now: t0.addingTimeInterval(60))
        XCTAssertEqual(c.start(now: t0.addingTimeInterval(61), permitted: true), .started)
        XCTAssertEqual(c.remaining(at: t0.addingTimeInterval(61)), 60, accuracy: 0.001)
    }
}

final class BluetoothRestoreLogicTests: XCTestCase {
    func testDisabledByDefault() {
        var b = BluetoothRestoreLogic()
        XCTAssertFalse(b.enabled)
        XCTAssertFalse(b.willSleep(currentlyOn: true))
        XCTAssertFalse(b.poweredOffByUs)
    }

    func testOriginallyOffNeverTurnsOn() {
        var b = BluetoothRestoreLogic(enabled: true)
        XCTAssertFalse(b.willSleep(currentlyOn: false))
        XCTAssertFalse(b.poweredOffByUs)
        XCTAssertFalse(b.didWake())
        XCTAssertFalse(b.appWillTerminate())
    }

    func testOriginallyOnTurnsOffAndRestores() {
        var b = BluetoothRestoreLogic(enabled: true)
        XCTAssertTrue(b.willSleep(currentlyOn: true))
        XCTAssertTrue(b.poweredOffByUs)
        XCTAssertFalse(b.willSleep(currentlyOn: true))
        XCTAssertTrue(b.didWake())
        XCTAssertFalse(b.poweredOffByUs)
        XCTAssertFalse(b.didWake())
    }

    func testTerminateRestoresOnce() {
        var b = BluetoothRestoreLogic(enabled: true)
        _ = b.willSleep(currentlyOn: true)
        XCTAssertTrue(b.appWillTerminate())
        XCTAssertFalse(b.appWillTerminate())
    }

    func testDisablingSettingRestores() {
        var b = BluetoothRestoreLogic(enabled: true)
        _ = b.willSleep(currentlyOn: true)
        XCTAssertTrue(b.setEnabled(false))
        XCTAssertFalse(b.enabled)
        XCTAssertFalse(b.poweredOffByUs)
        XCTAssertFalse(b.willSleep(currentlyOn: true))
    }

    func testEnablingSettingDoesNothing() {
        var b = BluetoothRestoreLogic(enabled: false)
        XCTAssertFalse(b.setEnabled(true))
        XCTAssertTrue(b.enabled)
        XCTAssertFalse(b.poweredOffByUs)
    }
}

final class ParsingTests: XCTestCase {
    func testPSOutputParsing() {
        let out = """
          1 /sbin/launchd
          100 /opt/homebrew/bin/ffmpeg -i in.mp4 out.mp4
          200 /Applications/Codex.app/Contents/MacOS/Codex --type=renderer
          300 /usr/local/bin/node ./bin/codex exec task
        bad line
        """
        let parsed = PSOutputParser.parse(out)
        XCTAssertEqual(parsed.map(\.pid), [1, 100, 200, 300])
        XCTAssertEqual(parsed[1].name, "ffmpeg")
        XCTAssertTrue(parsed[2].isGUIApp)
        XCTAssertFalse(parsed[1].isGUIApp)
        XCTAssertTrue(parsed[3].command.contains("codex exec"))
    }

    func testBlueutilPowerParsing() {
        XCTAssertEqual(Blueutil.parsePower("1\n"), true)
        XCTAssertEqual(Blueutil.parsePower("0\n"), false)
        XCTAssertNil(Blueutil.parsePower("not available"))
    }

    func testAgentJobLeaseRoundTrip() {
        let lease = AgentJobLease(id: "x", label: "ジョブ", expiresAt: Date(timeIntervalSince1970: 1_800_000_000), createdAt: Date(timeIntervalSince1970: 1_799_999_000))
        let data = AgentJobStore.encode(lease)!
        let decoded = AgentJobStore.decode(data)
        XCTAssertEqual(decoded?.id, "x")
        XCTAssertEqual(decoded?.label, "ジョブ")
        XCTAssertEqual(decoded?.expiresAt, lease.expiresAt)
        XCTAssertNil(AgentJobStore.decode(Data("oops".utf8)))
    }

    func testDurationFormatting() {
        XCTAssertEqual(SleepEngine.formatRemaining(nil), "無期限")
        XCTAssertEqual(SleepEngine.formatRemaining(65), "1:05")
        XCTAssertEqual(SleepEngine.formatRemaining(3661), "1:01:01")
        XCTAssertEqual(SleepEngine.formatRemaining(0), "0:00")
    }
}
