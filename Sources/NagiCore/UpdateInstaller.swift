import CryptoKit
import Darwin
import Foundation
import Security

struct InstalledRelease: Sendable {
    private struct Info: Decodable {
        let CFBundleIdentifier: String
        let CFBundleExecutable: String
        let CFBundleShortVersionString: String
        let CFBundleVersion: String
        let ReleaseCommit: String
        let ReleaseCommitTime: Int
        let ReleaseSigner: String
    }

    let build: ReleaseBuild
    let signer: String

    static func load(at app: URL, requiring pinnedSigner: String? = nil) throws -> Self {
        guard try fileStatus(app).st_mode & S_IFMT == S_IFDIR else { throw UpdateError.identity }
        let info = try PropertyListDecoder().decode(Info.self, from: metadata(at: app, path: "Contents/Info.plist"))
        let build = try JSONDecoder().decode(
            ReleaseBuild.self, from: metadata(at: app, path: "Contents/Resources/release.json")
        )
        let signer = info.ReleaseSigner
        guard build.isValid, info.CFBundleIdentifier == UpdateRelease.bundleID,
              info.CFBundleExecutable == UpdateRelease.product,
              info.CFBundleShortVersionString == build.version, info.CFBundleVersion == String(build.time),
              info.ReleaseCommit == build.commit, info.ReleaseCommitTime == build.time,
              validSigner(signer),
              pinnedSigner == nil || signer == pinnedSigner else { throw UpdateError.identity }

        var code: SecStaticCode?
        var requirement: SecRequirement?
        let rule = "identifier \"\(UpdateRelease.bundleID)\" and certificate leaf = H\"\(signer)\""
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              let requirement else { throw UpdateError.identity }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate))
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
            throw UpdateError.identity
        }
        return Self(build: build, signer: signer)
    }

    static func validSigner(_ value: String) -> Bool {
        value.range(of: "\\A[0-9A-F]{40}\\z", options: .regularExpression) != nil
    }

    func verifyCandidate(at app: URL, version: String) throws -> ReleaseBuild {
        let candidate = try Self.load(at: app, requiring: signer).build
        guard candidate.version == version, candidate.isNewer(than: build) else { throw UpdateError.identity }
        return candidate
    }

    private static func metadata(at bundle: URL, path: String) throws -> Data {
        let file = bundle.appendingPathComponent(path)
        let status = try fileStatus(file)
        guard status.st_mode & S_IFMT == S_IFREG, status.st_size > 0, status.st_size <= 16 * 1024,
              file.resolvingSymlinksInPath().path == bundle.resolvingSymlinksInPath().appendingPathComponent(path).path else {
            throw UpdateError.identity
        }
        return try Data(contentsOf: file)
    }
}

struct UpdateWorkspace: Sendable {
    let target: URL
    let root: URL

    var archive: URL { root.appendingPathComponent(UpdateRelease.asset) }
    var unpacked: URL { root.appendingPathComponent("unpacked", isDirectory: true) }
    var candidate: URL { unpacked.appendingPathComponent(UpdateRelease.app, isDirectory: true) }

    static func target(from app: URL) throws -> URL {
        let parent = app.deletingLastPathComponent().resolvingSymlinksInPath()
        let target = parent.appendingPathComponent(app.lastPathComponent, isDirectory: true)
        guard target.pathExtension == "app", !target.pathComponents.contains("AppTranslocation"),
              try fileStatus(target).st_mode & S_IFMT == S_IFDIR,
              FileManager.default.isWritableFile(atPath: parent.path) else { throw UpdateError.location }
        return target
    }

    static func create(beside app: URL) throws -> Self {
        let target = try target(from: app)
        let parent = target.deletingLastPathComponent()
        var template = parent.appendingPathComponent(UpdateRelease.workPrefix + "XXXXXX").path.utf8CString
        let root = template.withUnsafeMutableBufferPointer { bytes -> URL? in
            guard let path = mkdtemp(bytes.baseAddress) else { return nil }
            return URL(fileURLWithPath: String(cString: path), isDirectory: true)
        }
        guard let root else { throw UpdateError.location }
        return Self(target: target, root: root)
    }

    static func existing(beside target: URL, named name: String) throws -> Self {
        let suffix = name.dropFirst(UpdateRelease.workPrefix.count)
        guard name.hasPrefix(UpdateRelease.workPrefix), suffix.utf8.count == 6,
              suffix.utf8.allSatisfy({
                  (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
              }) else { throw UpdateError.location }
        let root = target.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        let status = try fileStatus(root)
        guard status.st_mode & (S_IFMT | 0o777) == (S_IFDIR | 0o700), status.st_uid == getuid() else {
            throw UpdateError.location
        }
        return Self(target: target, root: root)
    }

    func clean() {
        try? FileManager.default.removeItem(at: root)
    }
}

enum ReleaseArchive {
    static func extract(in work: UpdateWorkspace, offer: UpdateOffer) throws {
        try verify(work.archive, size: offer.size, digest: offer.digest)
        try FileManager.default.createDirectory(at: work.unpacked, withIntermediateDirectories: false)
        // bsdtar's default path checks reject traversal and writes through symlinks.
        try run("/usr/bin/tar", [
            "-xf", work.archive.path, "-C", work.unpacked.path,
            "--no-same-owner", "--no-same-permissions", "--no-mac-metadata",
            "--no-acls", "--no-xattrs", "--no-fflags"
        ], failure: .archive)
        let entries = try FileManager.default.contentsOfDirectory(atPath: work.unpacked.path)
        guard entries == [UpdateRelease.app], try fileStatus(work.candidate).st_mode & S_IFMT == S_IFDIR else {
            throw UpdateError.archive
        }
        try FileManager.default.removeItem(at: work.archive)
    }

    private static func verify(_ archive: URL, size: Int, digest: String) throws {
        let status = try fileStatus(archive)
        guard status.st_mode & S_IFMT == S_IFREG, status.st_size == size,
              size > 0, size <= UpdateRelease.downloadLimit else { throw UpdateError.size }
        let file = try FileHandle(forReadingFrom: archive)
        defer { try? file.close() }
        guard let header = try file.read(upToCount: 4), header == Data([0x50, 0x4b, 0x03, 0x04]) else {
            throw UpdateError.archive
        }
        var sha = SHA256()
        sha.update(data: header)
        var count = header.count
        while let chunk = try file.read(upToCount: 64 * 1024), !chunk.isEmpty {
            count += chunk.count
            guard count <= size else { throw UpdateError.size }
            sha.update(data: chunk)
        }
        guard count == size else { throw UpdateError.size }
        let actual = sha.finalize().map { String(format: "%02x", $0) }.joined()
        guard actual == digest else { throw UpdateError.digest }
    }
}

enum UpdateInstaller {
    private static let flag = "--app-update-install"

    static func launch(
        in work: UpdateWorkspace, current: InstalledRelease, candidate: ReleaseBuild
    ) throws {
        let process = Process()
        process.executableURL = work.target.appendingPathComponent("Contents/MacOS/\(UpdateRelease.product)")
        process.arguments = [
            flag, String(getpid()), work.root.lastPathComponent,
            current.build.commit, current.signer, candidate.version, candidate.commit
        ]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.environment = ["PATH": "/usr/bin:/bin"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    static func runIfRequested(arguments: [String], bundle: URL) -> Int32? {
        guard arguments.dropFirst().first == flag else { return nil }
        do {
            guard arguments.count == 8, let pid = Int32(arguments[2]), pid > 1,
                  getppid() == pid || getppid() == 1,
                  ReleaseBuild.validCommit(arguments[4]), InstalledRelease.validSigner(arguments[5]),
                  ReleaseBuild.validVersion(arguments[6]), ReleaseBuild.validCommit(arguments[7]),
                  arguments[7].hasPrefix(arguments[6].suffix(7)) else {
                throw UpdateError.install
            }
            let target = try UpdateWorkspace.target(from: bundle)
            let workspace = try UpdateWorkspace.existing(beside: target, named: arguments[3])
            try waitForExit(of: pid)
            try install(
                in: workspace, currentCommit: arguments[4], signer: arguments[5], version: arguments[6],
                commit: arguments[7]
            )
            return 0
        } catch {
            NSLog("%@ update: %@", UpdateRelease.product, error.localizedDescription)
            return 1
        }
    }

    private static func install(
        in work: UpdateWorkspace, currentCommit: String, signer: String, version: String, commit: String
    ) throws {
        let directory = open(work.target.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard directory >= 0 else { throw UpdateError.location }
        defer { close(directory) }
        guard flock(directory, LOCK_EX) == 0 else { throw UpdateError.install }
        var keepBackup = false
        defer { if !keepBackup { work.clean() } }

        let installed = try InstalledRelease.load(at: work.target, requiring: signer)
        guard installed.build.commit == currentCommit else { throw UpdateError.identity }
        do {
            guard try fileStatus(work.unpacked).st_mode & S_IFMT == S_IFDIR,
                  try installed.verifyCandidate(at: work.candidate, version: version).commit == commit else {
                throw UpdateError.identity
            }
            try replaceAndLaunchOrRollback(in: work, launch: openApp)
        } catch UpdateError.rollback {
            keepBackup = true
            throw UpdateError.rollback
        } catch {
            try? openApp(work.target)
            throw error
        }
    }

    static func replaceAndLaunchOrRollback(in work: UpdateWorkspace, launch: (URL) throws -> Void) throws {
        func exchange() -> Int32 {
            renameatx_np(AT_FDCWD, work.target.path, AT_FDCWD, work.candidate.path, UInt32(RENAME_SWAP))
        }
        guard exchange() == 0 else { throw UpdateError.install }
        do {
            try launch(work.target)
        } catch {
            guard exchange() == 0 else { throw UpdateError.rollback }
            throw error
        }
    }

    private static func waitForExit(of pid: Int32) throws {
        let queue = kqueue()
        guard queue >= 0 else { throw UpdateError.install }
        defer { close(queue) }

        var change = kevent(
            ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD | EV_ONESHOT),
            fflags: UInt32(NOTE_EXIT), data: 0, udata: nil
        )
        if kevent(queue, &change, 1, nil, 0, nil) == -1 {
            if errno == ESRCH { return }
            throw UpdateError.install
        }
        var event = kevent()
        var timeout = timespec(tv_sec: 60, tv_nsec: 0)
        guard kevent(queue, nil, 0, &event, 1, &timeout) == 1, event.flags & UInt16(EV_ERROR) == 0 else {
            throw UpdateError.install
        }
    }

    private static func openApp(_ app: URL) throws {
        try run("/usr/bin/open", ["-n", app.path], failure: .install)
    }
}

private func fileStatus(_ url: URL) throws -> stat {
    var status = stat()
    guard lstat(url.path, &status) == 0 else { throw UpdateError.location }
    return status
}

private func run(_ executable: String, _ arguments: [String], failure: UpdateError) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.environment = ["PATH": "/usr/bin:/bin"]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else { throw failure }
}
