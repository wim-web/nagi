import CryptoKit
import Foundation

enum UpdateNetwork {
    static func offer(for current: ReleaseBuild) async throws -> UpdateOffer? {
        let session = session(timeout: 30)
        defer { session.invalidateAndCancel() }
        let url = UpdateRelease.releasesAPI
        let (bytes, response) = try await session.bytes(for: request(url), delegate: RedirectPolicy(download: false))
        try check(response, allows: { $0 == url })
        var data = Data()
        for try await byte in bytes {
            guard data.count < 2 * 1024 * 1024 else { throw UpdateError.response }
            data.append(byte)
        }
        return try UpdateOffer.select(for: current, from: data)
    }

    static func download(
        _ offer: UpdateOffer, to file: URL, progress: @Sendable (Int) async -> Void
    ) async throws {
        let session = session(timeout: 20 * 60)
        defer { session.invalidateAndCancel() }
        let policy = RedirectPolicy(download: true)
        let (bytes, response) = try await session.bytes(for: request(offer.url), delegate: policy)
        try check(response, allows: { $0 == offer.url || RedirectPolicy.allowsAssetURL($0) })
        guard response.expectedContentLength == -1 || response.expectedContentLength == Int64(offer.size) else {
            throw UpdateError.size
        }
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw UpdateError.location
        }
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        var written = 0
        var chunk = Data(capacity: 64 * 1024)
        var lastPercent = 0
        for try await byte in bytes {
            guard written + chunk.count < offer.size else { throw UpdateError.size }
            chunk.append(byte)
            if chunk.count == 64 * 1024 {
                try Task.checkCancellation()
                try output.write(contentsOf: chunk)
                written += chunk.count
                chunk.removeAll(keepingCapacity: true)
                let percent = min(99, written * 100 / offer.size)
                if percent > lastPercent {
                    lastPercent = percent
                    await progress(percent)
                }
            }
        }
        guard written + chunk.count == offer.size else { throw UpdateError.size }
        try output.write(contentsOf: chunk)
    }

    private static func session(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = min(timeout, 30)
        config.timeoutIntervalForResource = timeout
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        return URLSession(configuration: config)
    }

    private static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(UpdateRelease.product, forHTTPHeaderField: "User-Agent")
        return request
    }

    private static func check(_ response: URLResponse, allows: (URL) -> Bool) throws {
        guard let http = response as? HTTPURLResponse, let url = http.url, allows(url) else {
            throw UpdateError.response
        }
        guard http.statusCode == 200 else { throw UpdateError.http(http.statusCode) }
    }
}

final class RedirectPolicy: NSObject, URLSessionTaskDelegate {
    private let download: Bool

    init(download: Bool) {
        self.download = download
    }

    static func allowsAssetURL(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.user == nil, parts.password == nil,
              parts.port == nil, parts.fragment == nil else { return false }
        return ["release-assets.githubusercontent.com", "objects.githubusercontent.com"].contains(parts.host)
            && parts.path.hasPrefix("/github-production-release-asset")
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        guard download, let url = request.url, Self.allowsAssetURL(url) else { return nil }
        return request
    }
}
