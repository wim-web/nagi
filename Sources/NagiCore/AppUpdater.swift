import AppKit
import Combine
import Foundation

@MainActor
public final class AppUpdater: ObservableObject {
    @Published public private(set) var status = "アップデートを確認…"
    @Published public private(set) var isBusy = false
    @Published public private(set) var hasUpdate = false

    public var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "開発ビルド"
    }

    private struct Pending {
        let work: UpdateWorkspace
        let current: InstalledRelease
        let candidate: ReleaseBuild
    }

    private enum Phase {
        case idle
        case checking
        case available(UpdateOffer, InstalledRelease)
        case downloading(UpdateWorkspace)
        case ready(Pending)
        case verifying(Pending)
        case confirmed(Pending)
        case stopped

        var workspace: UpdateWorkspace? {
            switch self {
            case .downloading(let work): return work
            case .ready(let pending), .verifying(let pending), .confirmed(let pending): return pending.work
            default: return nil
            }
        }
    }

    private var phase = Phase.idle
    private var checks: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var presentingAlert = false

    public init() {}

    public func start() {
        guard checks == nil, case .idle = phase else { return }
        checks = Task { [weak self] in
            guard (try? await Task.sleep(nanoseconds: 15_000_000_000)) != nil else { return }
            while !Task.isCancelled {
                self?.refresh(quiet: true)
                guard (try? await Task.sleep(nanoseconds: 4 * 60 * 60 * 1_000_000_000)) != nil else { return }
            }
        }
    }

    public func check() {
        guard !presentingAlert else { return }
        switch phase {
        case .available(let offer, let installed):
            showOffer(offer, installed: installed)
        case .ready(let pending):
            confirmInstall(pending)
        case .idle:
            refresh(quiet: false)
        default:
            break
        }
    }

    public func shutdown() {
        let ending = phase
        setPhase(.stopped)
        checks?.cancel()
        operation?.cancel()
        if case .confirmed(let pending) = ending {
            do {
                try UpdateInstaller.launch(in: pending.work, current: pending.current, candidate: pending.candidate)
                return
            } catch {
                NSLog("%@ update: %@", UpdateRelease.product, error.localizedDescription)
            }
        }
        ending.workspace?.clean()
    }

    public nonisolated static func runInstallerIfRequested() -> Int32? {
        UpdateInstaller.runIfRequested(arguments: CommandLine.arguments, bundle: Bundle.main.bundleURL)
    }

    private func refresh(quiet: Bool) {
        guard !presentingAlert else { return }
        let previous = phase
        switch previous {
        case .idle, .available: break
        default: return
        }
        setPhase(.checking)
        let bundle = Bundle.main.bundleURL
        operation = Task { [weak self] in
            let installed = await Task.detached { try? InstalledRelease.load(at: bundle) }.value
            guard let self, !Task.isCancelled else { return }
            guard let installed else {
                self.setPhase(.idle)
                if !quiet { self.showManualCheck() }
                return
            }
            do {
                let offer = try await UpdateNetwork.offer(for: installed.build)
                guard !Task.isCancelled else { return }
                if let offer {
                    self.setPhase(.available(offer, installed))
                    if !quiet { self.showOffer(offer, installed: installed) }
                } else {
                    self.setPhase(.idle)
                    if !quiet {
                        self.alert("最新版です", detail: self.version)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.setPhase(previous)
                if !quiet { self.showError(error) }
            }
        }
    }

    private func showOffer(_ offer: UpdateOffer, installed: InstalledRelease) {
        let message = offer.notes.isEmpty ? offer.version : "\(offer.version)\n\n\(offer.notes)"
        guard alert("アップデートがあります", detail: message, primary: "ダウンロード", secondary: "あとで") else {
            return
        }
        guard case .available = phase else { return }
        do {
            let work = try UpdateWorkspace.create(beside: Bundle.main.bundleURL)
            setPhase(.downloading(work))
            operation = Task { [weak self] in
                guard let self else {
                    work.clean()
                    return
                }
                do {
                    try await UpdateNetwork.download(offer, to: work.archive) { [weak self] percent in
                        await self?.showProgress(percent)
                    }
                    try Task.checkCancellation()
                    self.status = "アップデートを検証中…"
                    let candidate = try await Task.detached {
                        try ReleaseArchive.extract(in: work, offer: offer)
                        return try installed.verifyCandidate(at: work.candidate, version: offer.version)
                    }.value
                    try Task.checkCancellation()
                    let pending = Pending(work: work, current: installed, candidate: candidate)
                    self.setPhase(.ready(pending))
                    self.confirmInstall(pending)
                } catch {
                    work.clean()
                    guard !Task.isCancelled else { return }
                    self.setPhase(.available(offer, installed))
                    self.showError(error)
                }
            }
        } catch {
            showError(error)
        }
    }

    private func showProgress(_ percent: Int) {
        if case .downloading = phase { status = "取得中 \(percent)%" }
    }

    private func confirmInstall(_ pending: Pending) {
        guard alert(
            "再起動して更新しますか？",
            detail: "\(UpdateRelease.product) \(pending.candidate.version) に更新します。",
            primary: "再起動して更新",
            secondary: "あとで"
        ) else { return }
        guard case .ready = phase else { return }
        setPhase(.verifying(pending))
        operation = Task { [weak self] in
            do {
                try await Task.detached {
                    let installed = try InstalledRelease.load(at: pending.work.target, requiring: pending.current.signer)
                    guard installed.build == pending.current.build,
                          try installed.verifyCandidate(at: pending.work.candidate, version: pending.candidate.version)
                            == pending.candidate else { throw UpdateError.identity }
                }.value
                guard let self, !Task.isCancelled else { return }
                self.setPhase(.confirmed(pending))
                NSApp.terminate(nil)
            } catch {
                pending.work.clean()
                guard let self, !Task.isCancelled else { return }
                self.setPhase(.idle)
                self.showError(error)
            }
        }
    }

    private func showManualCheck() {
        if alert(
            "GitHub でアップデートを確認",
            detail: "このビルドは手動で更新できます。",
            primary: "リリースを開く",
            secondary: "閉じる"
        ) {
            NSWorkspace.shared.open(UpdateRelease.releasesPage)
        }
    }

    private func showError(_ error: Error) {
        alert("アップデートを確認できませんでした", detail: error.localizedDescription)
    }

    @discardableResult
    private func alert(_ title: String, detail: String, primary: String = "OK", secondary: String? = nil) -> Bool {
        presentingAlert = true
        defer { presentingAlert = false }
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: primary)
        if let secondary { alert.addButton(withTitle: secondary) }
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func setPhase(_ next: Phase) {
        phase = next
        switch next {
        case .idle:
            (status, isBusy, hasUpdate) = ("アップデートを確認…", false, false)
        case .checking:
            (status, isBusy, hasUpdate) = ("確認中…", true, false)
        case .available(let offer, _):
            (status, isBusy, hasUpdate) = ("更新あり \(offer.version)", false, true)
        case .downloading:
            (status, isBusy, hasUpdate) = ("取得中 0%", true, true)
        case .ready:
            (status, isBusy, hasUpdate) = ("再起動して更新…", false, true)
        case .verifying:
            (status, isBusy, hasUpdate) = ("アップデートを検証中…", true, true)
        case .confirmed:
            (status, isBusy, hasUpdate) = ("再起動しています…", true, true)
        case .stopped:
            (status, isBusy, hasUpdate) = ("アップデートを確認…", false, false)
        }
    }
}
