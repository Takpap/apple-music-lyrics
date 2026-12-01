import Darwin
import Foundation

struct UpdateInstaller {
    private enum InstallError: LocalizedError {
        case destinationUnavailable
        case invalidApplication
        case commandFailed(String, Int32)
        case rollbackFailed(URL)

        var errorDescription: String? {
            switch self {
            case .destinationUnavailable:
                return L("无法替换当前位置的应用。请将应用移到可写的「应用程序」文件夹后重试。",
                         "The app cannot be replaced at its current location. Move it to a writable Applications folder and try again.")
            case .invalidApplication:
                return L("安装镜像中的应用标识或版本有误。", "The app in the disk image has an unexpected identifier or version.")
            case let .commandFailed(command, status):
                return L("更新命令 \(command) 失败（\(status)）。", "Update command \(command) failed (\(status)).")
            case let .rollbackFailed(backup):
                return L("无法恢复旧版。备份位置：\(backup.path)", "Could not restore the previous version. Backup: \(backup.path)")
            }
        }
    }

    func install(
        version: SemanticVersion,
        replacing bundle: Bundle = .main,
        download: (URL) async throws -> URL
    ) async throws {
        let destination = bundle.bundleURL.resolvingSymlinksInPath()
        let parent = destination.deletingLastPathComponent()
        let files = FileManager.default
        guard destination.pathExtension == "app",
              let identifier = bundle.bundleIdentifier,
              files.isWritableFile(atPath: parent.path) else {
            throw InstallError.destinationUnavailable
        }

        let staging = parent.appendingPathComponent(".apple-music-lyrics-update-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var preserveStaging = false
        defer {
            if !preserveStaging { try? files.removeItem(at: staging) }
        }
        let image = try await download(staging)
        try Task.checkCancellation()

        let mount = staging.appendingPathComponent("mount", isDirectory: true)
        let replacement = staging.appendingPathComponent(destination.lastPathComponent, isDirectory: true)
        try files.createDirectory(at: mount, withIntermediateDirectories: false)
        try run("/usr/bin/hdiutil", ["attach", image.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path])
        preserveStaging = true
        do {
            let source = mount.appendingPathComponent("Apple Music Lyrics.app", isDirectory: true)
            guard let candidate = Bundle(url: source), candidate.bundleIdentifier == identifier,
                  let candidateVersion = candidate.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  SemanticVersion(candidateVersion) == version else {
                throw InstallError.invalidApplication
            }
            try run("/usr/bin/ditto", [source.path, replacement.path])
        } catch {
            if (try? run("/usr/bin/hdiutil", ["detach", mount.path])) != nil { preserveStaging = false }
            throw error
        }
        try run("/usr/bin/hdiutil", ["detach", mount.path])
        preserveStaging = false
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", replacement.path])
        try Task.checkCancellation()

        try swap(destination, replacement)
        do {
            try scheduleRelaunch(at: destination)
        } catch {
            do {
                try swap(destination, replacement)
            } catch {
                preserveStaging = true
                throw InstallError.rollbackFailed(replacement)
            }
            throw error
        }
    }

    private func swap(_ destination: URL, _ replacement: URL) throws {
        try destination.withUnsafeFileSystemRepresentation { target in
            try replacement.withUnsafeFileSystemRepresentation { staged in
                guard renameatx_np(AT_FDCWD, target, AT_FDCWD, staged, UInt32(RENAME_SWAP)) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            }
        }
    }

    private func scheduleRelaunch(at destination: URL) throws {
        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        launcher.arguments = ["-c", """
            attempts=0
            while kill -0 "$1" 2>/dev/null; do
                [ "$attempts" -lt 120 ] || exit 1
                attempts=$((attempts + 1))
                /bin/sleep 0.25
            done
            /usr/bin/open -n "$2" || /usr/bin/open -R "$2"
            """, "relaunch-update", String(ProcessInfo.processInfo.processIdentifier), destination.path]
        launcher.standardInput = FileHandle.nullDevice
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice
        try launcher.run()
    }

    private func run(_ executable: String, _ arguments: [String]) throws {
        let process = Process()
        let executableURL = URL(fileURLWithPath: executable)
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw InstallError.commandFailed(executableURL.lastPathComponent, process.terminationStatus)
        }
    }
}
