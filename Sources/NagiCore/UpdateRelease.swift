import Foundation

enum UpdateRelease {
    static let product = "Nagi"
    static let bundleID = "local.nagi.app"
    static let repository = "wim-web/nagi"
    static let asset = "\(product).zip"
    static let app = "\(product).app"
    static let workPrefix = ".\(product.lowercased())-update-"
    static let releasesPage = URL(string: "https://github.com/\(repository)/releases")!
    static let releasesAPI = URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=30")!
    static let downloadLimit = 256 * 1024 * 1024

    static func downloadURL(for version: String) -> URL {
        releasesPage.appendingPathComponent("download/v\(version)/\(asset)")
    }
}

struct ReleaseBuild: Codable, Equatable, Sendable {
    let version: String
    let commit: String
    let time: Int

    var isValid: Bool {
        Self.validVersion(version) && Self.validCommit(commit)
            && commit.hasPrefix(version.suffix(7)) && time > 0
    }

    func isNewer(than current: Self) -> Bool {
        commit != current.commit && time > current.time
    }

    static func validVersion(_ value: String) -> Bool {
        value.matches("\\A[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}-[0-9a-f]{7}\\z")
    }

    static func validCommit(_ value: String) -> Bool {
        value.matches("\\A[0-9a-f]{40}\\z")
    }
}

struct UpdateOffer: Equatable, Sendable {
    let version: String
    let size: Int
    let digest: String
    let notes: String

    var url: URL { UpdateRelease.downloadURL(for: version) }

    static func select(for current: ReleaseBuild, from data: Data) throws -> Self? {
        let rows = try JSONDecoder().decode([ReleaseRow].self, from: data)
        let dates = ISO8601DateFormatter()
        let releases = rows.compactMap { row -> (date: Date, offer: Self)? in
            guard !row.draft, !row.prerelease, row.tag_name.hasPrefix("v") else { return nil }
            let version = String(row.tag_name.dropFirst())
            guard ReleaseBuild.validVersion(version),
                  let published = row.published_at, let date = dates.date(from: published) else {
                return nil
            }
            let assets = row.assets.filter { $0.name == UpdateRelease.asset }
            guard assets.count == 1, let item = assets.first,
                  item.browser_download_url == UpdateRelease.downloadURL(for: version).absoluteString,
                  item.size > 0, item.size <= UpdateRelease.downloadLimit,
                  let digest = item.digest, digest.matches("\\Asha256:[0-9a-f]{64}\\z") else {
                return nil
            }
            let notes = (row.body ?? "").split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let changes = notes.filter { $0.hasPrefix("- ") }
            let summary = (changes.isEmpty ? Array(notes.prefix(1)) : Array(changes.prefix(8)))
                .map { String($0.prefix(220)) }.joined(separator: "\n")
            return (date, Self(version: version, size: item.size, digest: String(digest.dropFirst(7)), notes: summary))
        }.sorted { $0.date > $1.date }

        let installedDate = releases.filter { current.commit.hasPrefix($0.offer.version.suffix(7)) }
            .map(\.date).max()
        let cutoff = max(Date(timeIntervalSince1970: TimeInterval(current.time)), installedDate ?? .distantPast)
        return releases.first { $0.date > cutoff && !current.commit.hasPrefix($0.offer.version.suffix(7)) }?.offer
    }
}

private struct ReleaseRow: Decodable {
    struct Asset: Decodable {
        let name: String
        let size: Int
        let browser_download_url: String
        let digest: String?
    }

    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let published_at: String?
    let body: String?
    let assets: [Asset]
}

enum UpdateError: LocalizedError {
    case response
    case http(Int)
    case size
    case digest
    case archive
    case identity
    case location
    case install
    case rollback

    var errorDescription: String? {
        switch self {
        case .response: return "GitHub の応答を確認できませんでした。"
        case .http(let status): return "GitHub との通信に失敗しました (HTTP \(status))。"
        case .size: return "ダウンロードしたファイルのサイズが一致しません。"
        case .digest: return "ダウンロードしたファイルの SHA-256 が一致しません。"
        case .archive: return "アップデートの ZIP を展開できませんでした。"
        case .identity: return "アプリの署名またはリリース情報を確認できませんでした。"
        case .location: return "アプリを書き込み可能なアプリケーションフォルダに移動してください。"
        case .install: return "アップデートのインストールに失敗しました。"
        case .rollback: return "以前のアプリを復元できませんでした。バックアップを保存しました。"
        }
    }
}

extension String {
    fileprivate func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}
