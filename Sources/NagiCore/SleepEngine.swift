import Foundation

/// スリープ防止の判定を担う純粋ロジック。
/// 実際の IOPMAssertion の取得・解放はアプリ側が snapshot.assertion に従って行う。
public struct SleepEngine {
    public var settings: SleepSettings
    public private(set) var manualReason: Reason?
    public private(set) var autoReasons: [Reason] = []
    public private(set) var autoSuppressedByPower: Bool = false

    public init(settings: SleepSettings = SleepSettings()) {
        self.settings = settings
    }

    // MARK: - 手動操作

    /// 手動タイマーを開始する。duration が nil なら手動停止まで。
    public mutating func startManual(duration: TimeInterval?, now: Date) {
        if let duration {
            let clamped = max(1, duration)
            manualReason = Reason(
                id: "manual",
                kind: .manualTimer,
                label: "手動タイマー（\(Self.formatDuration(clamped))）",
                startedAt: now,
                expiresAt: now.addingTimeInterval(clamped)
            )
        } else {
            manualReason = Reason(
                id: "manual",
                kind: .manualUntilStopped,
                label: "手動停止まで",
                startedAt: now,
                expiresAt: nil
            )
        }
    }

    public mutating func stopManual() {
        manualReason = nil
    }

    /// 手動・自動・エージェントジョブのすべての理由を消す。
    public mutating func stopAll() {
        manualReason = nil
        autoReasons = []
    }

    // MARK: - 設定

    public mutating func setDisplayMode(_ mode: DisplayMode) {
        settings.displayMode = mode
    }

    public mutating func setAutoMode(_ enabled: Bool) {
        settings.autoModeEnabled = enabled
        if !enabled { autoReasons = [] }
    }

    public mutating func setAutoOnlyOnAC(_ onlyAC: Bool) {
        settings.autoOnlyOnAC = onlyAC
    }

    public mutating func setRules(_ rules: [AutoRule]) {
        settings.autoRules = rules
    }

    // MARK: - 定期評価

    /// 時間切れの手動タイマーを落とし、自動理由を現在の環境から再計算する。
    @discardableResult
    public mutating func tick(
        now: Date,
        power: PowerState,
        processes: [ProcessInfoLite],
        leases: [AgentJobLease]
    ) -> EngineSnapshot {
        if let manual = manualReason, let expires = manual.expiresAt, expires <= now {
            manualReason = nil
        }

        let autoSuppressed = settings.autoModeEnabled && settings.autoOnlyOnAC && power != .ac
        autoSuppressedByPower = autoSuppressed
        if !settings.autoModeEnabled || autoSuppressed {
            autoReasons = []
        } else {
            let previous = Dictionary(autoReasons.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var next: [Reason] = []

            for rule in settings.autoRules where rule.enabled {
                guard let label = match(rule: rule, processes: processes) else { continue }
                let id = "rule:\(rule.id)"
                let started = previous[id]?.startedAt ?? now
                let kind: ReasonKind
                switch rule.kind {
                case .processName: kind = .autoProcess
                case .pid: kind = .autoPID
                case .commandContains: kind = .autoCommand
                }
                next.append(Reason(id: id, kind: kind, label: label, startedAt: started, expiresAt: nil))
            }

            for lease in leases where lease.expiresAt > now {
                let id = "job:\(lease.id)"
                let started = previous[id]?.startedAt ?? lease.createdAt ?? now
                next.append(Reason(
                    id: id,
                    kind: .agentJob,
                    label: "AIジョブ: \(lease.label)",
                    startedAt: min(started, now),
                    expiresAt: lease.expiresAt
                ))
            }
            // 同じジョブの更新ファイルが同時に見えても、期限が最も遅い1件だけを保持する。
            let unique = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { a, b in
                (a.expiresAt ?? .distantFuture) >= (b.expiresAt ?? .distantFuture) ? a : b
            })
            autoReasons = unique.values.sorted { $0.id < $1.id }
        }

        return snapshot()
    }

    /// 現在の状態からスナップショットを作る（再計算なし）。
    public func snapshot() -> EngineSnapshot {
        var reasons: [Reason] = []
        if let manualReason { reasons.append(manualReason) }
        reasons.append(contentsOf: autoReasons)
        let active = !reasons.isEmpty
        let assertion: AssertionKind
        if !active {
            assertion = .none
        } else if settings.displayMode == .keepAwake {
            assertion = .systemAndDisplay
        } else {
            assertion = .systemOnly
        }
        let expiry = reasons.compactMap { $0.expiresAt }.min()
        return EngineSnapshot(
            isPreventingSleep: active,
            reasons: reasons,
            assertion: assertion,
            nearestExpiry: expiry,
            autoSuppressedByPower: autoSuppressedByPower,
            displayMode: settings.displayMode
        )
    }

    private func match(rule: AutoRule, processes: [ProcessInfoLite]) -> String? {
        switch rule.kind {
        case .processName(let name):
            let needle = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !needle.isEmpty else { return nil }
            guard let hit = processes.first(where: { proc in
                if proc.isGUIApp && !rule.includeGUI { return false }
                return proc.name.lowercased() == needle
            }) else { return nil }
            return "\(rule.displayLabel)（PID \(hit.pid)）"

        case .pid(let pid):
            guard let hit = processes.first(where: { $0.pid == pid }) else { return nil }
            return "\(rule.displayLabel)（\(hit.name)）"

        case .commandContains(let text):
            let needle = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !needle.isEmpty else { return nil }
            guard let hit = processes.first(where: { proc in
                if proc.isGUIApp && !rule.includeGUI { return false }
                return proc.command.lowercased().contains(needle)
            }) else { return nil }
            return "\(rule.displayLabel)（PID \(hit.pid)）"
        }
    }

    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.up))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return "\(h)時間\(m)分" }
        if m > 0 { return s > 0 ? "\(m)分\(s)秒" : "\(m)分" }
        return "\(s)秒"
    }

    public static func formatRemaining(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "無期限" }
        let total = Int(max(0, seconds).rounded(.up))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }
}
