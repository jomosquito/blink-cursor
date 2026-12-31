import AppKit
import Security

/// Finds newer builds on GitHub Releases and replaces the running app with one click.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case upToDate, installing
        case available(version: String, download: URL)
        case failed(String)
    }

    struct UpdateError: LocalizedError {
        var errorDescription: String?
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            var name: String
            var browser_download_url: URL
        }
        var tag_name: String
        var assets: [Asset]
    }

    nonisolated static let currentVersion =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"

    @Published private(set) var state = State.upToDate

    /// Looks for a newer build. Being offline is not an error worth showing.
    func check() async {
        // The "latest" endpoint leaves out prereleases, and test builds are prereleases.
        let list = URL(string: "https://api.github.com/repos/jomosquito/blink-cursor/releases?per_page=5")!
        var request = URLRequest(url: list, cachePolicy: .reloadIgnoringLocalCacheData)
        // CI machines share addresses that are often over GitHub's limit for anonymous requests.
        if let token = ProcessInfo.processInfo.environment["GITHUB_TOKEN"] {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let releases = try? JSONDecoder().decode([Release].self, from: data) else { return }
        for release in releases {
            guard let asset = release.assets.first(where: { $0.name == "BlinkCursor.zip" }) else { continue }
            let version = String(release.tag_name.trimmingPrefix("v"))
            if version != Self.currentVersion {
                state = .available(version: version, download: asset.browser_download_url)
            }
            return
        }
    }

    func install() async {
        guard case .available(_, let download) = state else { return }
        state = .installing
        do {
            let app = Bundle.main.bundleURL
            // macOS runs a freshly downloaded app from a hidden read-only copy until it is moved.
            guard !app.path.contains("/AppTranslocation/") else {
                throw UpdateError(errorDescription: "Move BlinkCursor to the Applications folder, reopen it, and update again.")
            }
            let files = FileManager.default
            let folder = try files.url(
                for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true
            )
            defer { try? files.removeItem(at: folder) }

            let (zip, response) = try await URLSession.shared.download(from: download)
            defer { try? files.removeItem(at: zip) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw UpdateError(errorDescription: "The update could not be downloaded.")
            }
            try unzip(zip, into: folder)
            let new = folder.appending(path: "BlinkCursor.app")
            try checkSameSigner(new)
            _ = try files.replaceItemAt(app, withItemAt: new)
            try relaunch(app)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func unzip(_ zip: URL, into folder: URL) throws {
        let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-xk", zip.path, folder.path])
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else {
            throw UpdateError(errorDescription: "The update could not be unpacked.")
        }
    }

    /// Accepts only an intact app with the same identifier and certificate as this one.
    /// This app is allowed to control the Mac, so it must never install someone else's code.
    private func checkSameSigner(_ app: URL) throws {
        func check(_ status: OSStatus) throws {
            guard status == errSecSuccess else {
                throw UpdateError(errorDescription: "The update is not signed by the maker of this app (\(status)).")
            }
        }
        var running: SecCode?
        try check(SecCodeCopySelf([], &running))
        var installed: SecStaticCode?
        try check(SecCodeCopyStaticCode(running!, [], &installed))
        var requirement: SecRequirement?
        try check(SecCodeCopyDesignatedRequirement(installed!, [], &requirement))
        var new: SecStaticCode?
        try check(SecStaticCodeCreateWithPath(app as CFURL, [], &new))
        let strict = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        try check(SecStaticCodeCheckValidity(new!, strict, requirement))
    }

    /// Opens the new version once this one has quit.
    private func relaunch(_ app: URL) throws {
        let script = "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\""
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        _ = try Process.run(URL(filePath: "/bin/sh"), arguments: ["-c", script, "sh", pid, app.path])
        NSApp.terminate(nil)
    }
}
