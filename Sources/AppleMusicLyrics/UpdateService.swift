import CryptoKit
import Foundation

struct SemanticVersion: Comparable, Equatable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    init?(_ value: String) {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingPrefix("v")
        let core = normalized.split(separator: "-", maxSplits: 1).first ?? ""
        let parts = core.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]),
              let minor = Int(parts[1]),
              let patch = Int(parts[2]),
              major >= 0, minor >= 0, patch >= 0 else { return nil }
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

struct AppUpdate: Equatable {
    let version: SemanticVersion
    let downloadURL: URL
    let assetName: String
    let checksumURL: URL
}

enum UpdateServiceError: LocalizedError, Equatable {
    case invalidCurrentVersion
    case invalidResponse
    case releaseDataInvalid
    case downloadUnavailable
    case checksumUnavailable
    case checksumMismatch
    case unableToSaveDownload

    var errorDescription: String? {
        switch self {
        case .invalidCurrentVersion: return "无法读取当前应用版本。"
        case .invalidResponse: return "更新服务器返回了无效响应。"
        case .releaseDataInvalid: return "无法解析最新版本信息。"
        case .downloadUnavailable: return "最新版本没有可用的 macOS 安装镜像。"
        case .checksumUnavailable: return "无法验证更新文件的完整性。"
        case .checksumMismatch: return "更新文件校验失败，下载内容可能不完整。"
        case .unableToSaveDownload: return L("无法保存更新文件。", "Could not save the update file.")
        }
    }
}

final class UpdateService: @unchecked Sendable {
    private static let repositoryPath = "/Takpap/apple-music-lyrics"
    static let latestReleaseURL = URL(
        string: "https://api.github.com/repos/Takpap/apple-music-lyrics/releases/latest"
    )!

    private let session: URLSession
    private let currentVersion: SemanticVersion?

    init(
        session: URLSession = .shared,
        currentVersion: String? = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String
    ) {
        self.session = session
        self.currentVersion = currentVersion.flatMap(SemanticVersion.init)
    }

    func checkForUpdate() async throws -> AppUpdate? {
        guard currentVersion != nil else { throw UpdateServiceError.invalidCurrentVersion }
        var request = request(for: Self.latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        try Self.validate(response)
        return try availableUpdate(from: data)
    }

    func availableUpdate(from data: Data) throws -> AppUpdate? {
        guard let currentVersion else { throw UpdateServiceError.invalidCurrentVersion }
        let release: GitHubRelease
        do {
            release = try JSONDecoder().decode(GitHubRelease.self, from: data)
        } catch {
            throw UpdateServiceError.releaseDataInvalid
        }
        guard !release.draft, !release.prerelease,
              let version = SemanticVersion(release.tagName),
              version > currentVersion else { return nil }

        let assetName = "Apple-Music-Lyrics-\(version)-macos-universal.dmg"
        let dmg = release.assets.first {
            $0.name == assetName && Self.isTrustedAssetURL($0.downloadURL, version: version, name: $0.name)
        }
        let checksum = release.assets.first {
            $0.name == "SHA256SUMS.txt" && Self.isTrustedAssetURL($0.downloadURL, version: version, name: $0.name)
        }
        guard let dmg else { throw UpdateServiceError.downloadUnavailable }
        guard let checksum else { throw UpdateServiceError.checksumUnavailable }
        return AppUpdate(
            version: version,
            downloadURL: dmg.downloadURL,
            assetName: dmg.name,
            checksumURL: checksum.downloadURL
        )
    }

    func download(_ update: AppUpdate, to directory: URL) async throws -> URL {
        guard update.assetName == "Apple-Music-Lyrics-\(update.version)-macos-universal.dmg",
              Self.isTrustedAssetURL(update.downloadURL, version: update.version, name: update.assetName),
              Self.isTrustedAssetURL(update.checksumURL, version: update.version, name: "SHA256SUMS.txt") else {
            throw UpdateServiceError.releaseDataInvalid
        }
        let (checksumData, checksumResponse) = try await session.data(
            for: request(for: update.checksumURL)
        )
        try Self.validate(checksumResponse)
        guard let checksumText = String(data: checksumData, encoding: .utf8),
              let expectedHash = Self.expectedSHA256(
                in: checksumText,
                for: update.assetName
              ) else { throw UpdateServiceError.checksumUnavailable }

        let (temporaryURL, downloadResponse) = try await session.download(
            for: request(for: update.downloadURL)
        )
        try Self.validate(downloadResponse)
        let data = try Data(contentsOf: temporaryURL, options: .mappedIfSafe)
        let actualHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actualHash.caseInsensitiveCompare(expectedHash) == .orderedSame else {
            throw UpdateServiceError.checksumMismatch
        }

        let destination = directory.appendingPathComponent(update.assetName)
        do {
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            return destination
        } catch {
            throw UpdateServiceError.unableToSaveDownload
        }
    }

    static func expectedSHA256(in contents: String, for assetName: String) -> String? {
        for line in contents.components(separatedBy: .newlines) {
            let fields = line.split(whereSeparator: { $0.isWhitespace })
            guard fields.count >= 2 else { continue }
            let hash = String(fields[0])
            let name = fields.dropFirst().joined(separator: " ").trimmingPrefix("*")
            if name == assetName,
               hash.count == 64,
               hash.allSatisfy({ $0.isHexDigit }) {
                return hash.lowercased()
            }
        }
        return nil
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(
            "Apple-Music-Lyrics/\(currentVersion?.description ?? "unknown")",
            forHTTPHeaderField: "User-Agent"
        )
        request.timeoutInterval = 30
        return request
    }

    private static func validate(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse,
              (200...299).contains(response.statusCode) else {
            throw UpdateServiceError.invalidResponse
        }
    }

    private static func isTrustedReleaseURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com"
    }

    private static func isTrustedAssetURL(_ url: URL, version: SemanticVersion, name: String) -> Bool {
        isTrustedReleaseURL(url)
            && url.path == "\(repositoryPath)/releases/download/v\(version)/\(name)"
    }
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let draft: Bool
    let prerelease: Bool
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case draft
        case prerelease
        case assets
    }
}

private struct GitHubReleaseAsset: Decodable {
    let name: String
    let downloadURL: URL

    enum CodingKeys: String, CodingKey {
        case name
        case downloadURL = "browser_download_url"
    }
}

private extension String {
    func trimmingPrefix(_ prefix: Character) -> String {
        first == prefix ? String(dropFirst()) : self
    }

    func trimmingPrefix(_ prefix: String) -> String {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : self
    }
}
