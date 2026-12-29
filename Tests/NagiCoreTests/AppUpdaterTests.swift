import CryptoKit
import Foundation
import XCTest
@testable import NagiCore

final class AppUpdaterTests: XCTestCase {
    private let current = ReleaseBuild(version: "2026.01.01-aaaaaaa", commit: String(repeating: "a", count: 40),
                                       time: 1_767_225_600)

    func testSelectsNewestStableReleaseFromFixedAssetURL() throws {
        let rows = [
            row("2026.01.02-bbbbbbb", published: "2026-01-02T03:00:00Z"),
            row("2026.01.05-ccccccc", published: "2026-01-05T03:00:00Z", prerelease: true),
            row("2026.01.04-ddddddd", published: "2026-01-04T03:00:00Z", draft: true),
            row("2026.01.03-eeeeeee", published: "2026-01-03T03:00:00Z", notes: "Changes\n- First\n- Second"),
        ]
        let offer = try XCTUnwrap(UpdateOffer.select(for: current, from: JSONSerialization.data(withJSONObject: rows)))
        XCTAssertEqual(offer.version, "2026.01.03-eeeeeee")
        XCTAssertEqual(offer.url.absoluteString,
                       "https://github.com/\(UpdateRelease.repository)/releases/download/v2026.01.03-eeeeeee/\(UpdateRelease.asset)")
        XCTAssertEqual(offer.notes, "- First\n- Second")
    }

    func testCurrentCommitAndItsPublicationPreventOffersForOlderReleases() throws {
        let rows = [
            row("2026.01.04-aaaaaaa", published: "2026-01-04T03:00:00Z"),
            row("2026.01.03-bbbbbbb", published: "2026-01-03T03:00:00Z"),
            row("2025.12.30-ccccccc", published: "2025-12-30T03:00:00Z"),
        ]
        XCTAssertNil(try UpdateOffer.select(for: current, from: JSONSerialization.data(withJSONObject: rows)))
        XCTAssertNil(try UpdateOffer.select(for: current, from: JSONSerialization.data(withJSONObject: [rows[2]])))
        let earlier = ReleaseBuild(version: "2025.12.30-bbbbbbb", commit: String(repeating: "b", count: 40),
                                   time: current.time - 1)
        XCTAssertFalse(earlier.isNewer(than: current))
        XCTAssertFalse(current.isNewer(than: current))
    }

    func testRejectsInvalidAssetAndVersion() throws {
        let date = "2026-01-03T03:00:00Z"
        let rows = [
            row("2026.01.03-bbbbbbb", published: date, downloadURL: "https://other.example/\(UpdateRelease.asset)"),
            row("2026.01.03-ccccccc", published: date, size: UpdateRelease.downloadLimit + 1),
            row("2026.01.03-ddddddd", published: date, digest: nil),
            row("2026.01.03-eeeeeeee", published: date),
            row("2026.01.03-EEEEEEE", published: date),
        ]
        XCTAssertNil(try UpdateOffer.select(for: current, from: JSONSerialization.data(withJSONObject: rows)))
    }

    func testRedirectsOnlyAcceptHTTPSReleaseAssetHosts() throws {
        for allowed in ["release-assets.githubusercontent.com", "objects.githubusercontent.com"] {
            XCTAssertTrue(RedirectPolicy.allowsAssetURL(
                try XCTUnwrap(URL(string: "https://\(allowed)/github-production-release-asset-2e65be/123?test=1"))
            ))
        }
        for blocked in [
            "http://release-assets.githubusercontent.com/github-production-release-asset-2e65be/123",
            "https://release-assets.githubusercontent.com.other.example/github-production-release-asset-2e65be/123",
            "https://user@release-assets.githubusercontent.com/github-production-release-asset-2e65be/123",
            "https://release-assets.githubusercontent.com:8080/github-production-release-asset-2e65be/123",
            "https://release-assets.githubusercontent.com/other/123",
        ] {
            XCTAssertFalse(RedirectPolicy.allowsAssetURL(try XCTUnwrap(URL(string: blocked))))
        }
    }

    func testExtractsOnlyAfterCheckingArchiveSizeAndDigest() throws {
        try withWorkspace { work in
            try makeBundle(at: work.target, marker: "update")
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-c", "-k", "--keepParent", "--norsrc", work.target.path, work.archive.path]
            try ditto.run()
            ditto.waitUntilExit()
            XCTAssertEqual(ditto.terminationStatus, 0)

            let archive = try Data(contentsOf: work.archive)
            let digest = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
            let version = "2026.01.03-bbbbbbb"
            XCTAssertThrowsError(try ReleaseArchive.extract(in: work, offer: UpdateOffer(
                version: version, size: archive.count + 1, digest: digest, notes: ""
            )))
            XCTAssertThrowsError(try ReleaseArchive.extract(in: work, offer: UpdateOffer(
                version: version, size: archive.count, digest: String(repeating: "0", count: 64), notes: ""
            )))
            XCTAssertFalse(FileManager.default.fileExists(atPath: work.unpacked.path))

            try ReleaseArchive.extract(in: work, offer: UpdateOffer(
                version: version, size: archive.count, digest: digest, notes: ""
            ))
            XCTAssertEqual(try marker(at: work.candidate), "update")
            XCTAssertFalse(FileManager.default.fileExists(atPath: work.archive.path))
        }
    }

    func testInstallerRollsBackAfterLaunchFails() throws {
        try withWorkspace { work in
            try makeBundle(at: work.target, marker: "original")
            try makeBundle(at: work.candidate, marker: "update")
            XCTAssertThrowsError(try UpdateInstaller.replaceAndLaunchOrRollback(in: work) { target in
                XCTAssertEqual(try self.marker(at: target), "update")
                XCTAssertEqual(try self.marker(at: work.candidate), "original")
                throw UpdateError.install
            })
            XCTAssertEqual(try marker(at: work.target), "original")
            XCTAssertEqual(try marker(at: work.candidate), "update")
        }
    }

    func testInstallerKeepsBackupUntilLaunchSucceeds() throws {
        try withWorkspace { work in
            try makeBundle(at: work.target, marker: "original")
            try makeBundle(at: work.candidate, marker: "update")
            try UpdateInstaller.replaceAndLaunchOrRollback(in: work) { target in
                XCTAssertEqual(try self.marker(at: target), "update")
                XCTAssertEqual(try self.marker(at: work.candidate), "original")
            }
            XCTAssertEqual(try marker(at: work.target), "update")
            XCTAssertEqual(try marker(at: work.candidate), "original")
        }
    }

    func testInstallerRetainsBackupWhenRollbackCannotSwap() throws {
        try withWorkspace { work in
            try makeBundle(at: work.target, marker: "original")
            try makeBundle(at: work.candidate, marker: "update")
            XCTAssertThrowsError(try UpdateInstaller.replaceAndLaunchOrRollback(in: work) { target in
                try FileManager.default.removeItem(at: target)
                throw UpdateError.install
            }) { error in
                guard case UpdateError.rollback = error else {
                    return XCTFail("Expected rollback failure, got \(error)")
                }
            }
            XCTAssertEqual(try marker(at: work.candidate), "original")
        }
    }

    func testInstallerRejectsWorkspacePathOutsideParent() throws {
        try withWorkspace { work in
            XCTAssertThrowsError(try UpdateWorkspace.existing(beside: work.target, named: "../\(work.root.lastPathComponent)"))
            let existing = try UpdateWorkspace.existing(beside: work.target, named: work.root.lastPathComponent)
            XCTAssertEqual(existing.root.path, work.root.path)
        }
    }

    func testAdHocSignatureCannotAuthorizeUpdateEvenWithValidMetadata() throws {
        try withWorkspace { work in
            let info: [String: Any] = [
                "CFBundleIdentifier": UpdateRelease.bundleID,
                "CFBundleExecutable": UpdateRelease.product,
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": current.version,
                "CFBundleVersion": String(current.time),
                "ReleaseCommit": current.commit,
                "ReleaseCommitTime": current.time,
                "ReleaseSigner": String(repeating: "A", count: 40),
            ]
            let contents = work.target.appendingPathComponent("Contents", isDirectory: true)
            let resources = contents.appendingPathComponent("Resources", isDirectory: true)
            let executables = contents.appendingPathComponent("MacOS", isDirectory: true)
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"),
                                             to: executables.appendingPathComponent(UpdateRelease.product))
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            try JSONEncoder().encode(current).write(to: resources.appendingPathComponent("release.json"))

            let codesign = Process()
            codesign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            codesign.arguments = ["--force", "--sign", "-", work.target.path]
            codesign.standardError = FileHandle.nullDevice
            try codesign.run()
            codesign.waitUntilExit()
            XCTAssertEqual(codesign.terminationStatus, 0)
            XCTAssertThrowsError(try InstalledRelease.load(at: work.target))
        }
    }

    private func row(
        _ version: String, published: String, prerelease: Bool = false, draft: Bool = false, notes: String = "",
        downloadURL: String? = nil, size: Int = 100, digest: String? = "sha256:" + String(repeating: "a", count: 64)
    ) -> [String: Any] {
        let asset: [String: Any] = [
            "name": UpdateRelease.asset,
            "size": size,
            "digest": digest as Any? ?? NSNull(),
            "browser_download_url": downloadURL ?? UpdateRelease.downloadURL(for: version).absoluteString,
        ]
        return [
            "tag_name": "v" + version, "draft": draft, "prerelease": prerelease,
            "published_at": published, "body": notes, "assets": [asset],
        ]
    }

    private func withWorkspace(_ body: (UpdateWorkspace) throws -> Void) throws {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: parent) }
        let target = parent.appendingPathComponent(UpdateRelease.app, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        try body(UpdateWorkspace.create(beside: target))
    }

    private func makeBundle(at bundle: URL, marker: String) throws {
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        try Data(marker.utf8).write(to: bundle.appendingPathComponent("marker"))
    }

    private func marker(at bundle: URL) throws -> String {
        try String(contentsOf: bundle.appendingPathComponent("marker"), encoding: .utf8)
    }
}
