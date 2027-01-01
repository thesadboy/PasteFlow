import Foundation
import Combine
import AppKit

public class UpdateManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    public static let shared = UpdateManager()

    public static let mirrorProxyPrefix = "https://gh-proxy.com/"

    @Published public var isChecking = false
    @Published public var isDownloading = false
    @Published public var downloadProgress: Double = 0.0
    @Published public var updateStatus: String? = nil
    @Published public var newVersionURL: URL? = nil
    @Published public var downloadURL: URL? = nil
    @Published public var newVersionString: String? = nil

    private let repoURL = "https://api.github.com/repos/thesadboy/PasteFlow/releases/latest"
    private let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"

    private var activeDownloadCandidates: [URL] = []
    private var activeDownloadIndex: Int = 0
    private var activeSession: URLSession?

    private override init() {
        super.init()
    }

    /// Combines the built-in mirror proxy prefix with a target GitHub URL.
    public static func proxiedURL(for rawURLString: String, prefix: String = mirrorProxyPrefix) -> URL? {
        let trimmedTarget = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTarget.isEmpty else { return nil }

        var trimmedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrefix.isEmpty else {
            return URL(string: trimmedTarget)
        }

        if !trimmedPrefix.lowercased().hasPrefix("http://") && !trimmedPrefix.lowercased().hasPrefix("https://") {
            trimmedPrefix = "https://" + trimmedPrefix
        }
        if !trimmedPrefix.hasSuffix("/") {
            trimmedPrefix += "/"
        }
        return URL(string: trimmedPrefix + trimmedTarget)
    }

    private func candidateURLs(for rawURLString: String) -> [URL] {
        var candidates: [URL] = []
        if let proxied = Self.proxiedURL(for: rawURLString) {
            candidates.append(proxied)
        }
        if let direct = URL(string: rawURLString), !candidates.contains(direct) {
            candidates.append(direct)
        }
        return candidates
    }

    public func checkForUpdates() {
        guard !isChecking && !isDownloading else { return }

        let candidates = candidateURLs(for: repoURL)
        guard !candidates.isEmpty else {
            setFailed(message: "检查失败：无效的更新地址")
            return
        }

        DispatchQueue.main.async {
            self.isChecking = true
            self.updateStatus = "正在检查更新..."
            self.newVersionURL = nil
            self.downloadURL = nil
            self.newVersionString = nil
        }

        attemptCheckUpdate(candidates: candidates, index: 0)
    }

    private func attemptCheckUpdate(candidates: [URL], index: Int) {
        let url = candidates[index]
        let hasFallback = index + 1 < candidates.count

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }

            if let error {
                if hasFallback {
                    self.attemptCheckUpdate(candidates: candidates, index: index + 1)
                } else {
                    self.setFailed(message: "网络错误: \(error.localizedDescription)")
                }
                return
            }

            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                if hasFallback {
                    self.attemptCheckUpdate(candidates: candidates, index: index + 1)
                } else if httpResponse.statusCode == 403 {
                    self.setFailed(message: "请求频繁，请稍后再试 (GitHub API 限制)")
                } else {
                    self.setFailed(message: "检查更新失败 (HTTP \(httpResponse.statusCode))")
                }
                return
            }

            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String,
                  let htmlURLStr = json["html_url"] as? String else {
                if hasFallback {
                    self.attemptCheckUpdate(candidates: candidates, index: index + 1)
                } else {
                    self.setFailed(message: "获取更新信息失败")
                }
                return
            }

            var dmgURLStr: String? = nil
            if let assets = json["assets"] as? [[String: Any]] {
                for asset in assets {
                    if let name = asset["name"] as? String, name.hasSuffix(".dmg"),
                       let downloadURL = asset["browser_download_url"] as? String {
                        dmgURLStr = downloadURL
                        break
                    }
                }
            }

            let latestVersion = tagName.replacingOccurrences(of: "v", with: "")

            DispatchQueue.main.async {
                self.isChecking = false
                if Self.compareVersions(latest: latestVersion, current: self.currentVersion) {
                    self.updateStatus = "发现新版本：v\(latestVersion)"
                    self.newVersionString = latestVersion
                    self.newVersionURL = URL(string: htmlURLStr)
                    if let dmg = dmgURLStr {
                        self.downloadURL = URL(string: dmg)
                    }
                } else {
                    self.updateStatus = "已是最新版本（v\(self.currentVersion)）"
                }
            }
        }.resume()
    }

    public func downloadAndInstall() {
        guard let rawURL = downloadURL else { return }

        let candidates = candidateURLs(for: rawURL.absoluteString)
        guard !candidates.isEmpty else { return }

        activeDownloadCandidates = candidates
        activeDownloadIndex = 0

        DispatchQueue.main.async {
            self.isDownloading = true
            self.downloadProgress = 0.0
            self.updateStatus = "正在连接下载..."
        }

        startDownload(at: 0)
    }

    private func startDownload(at index: Int) {
        guard activeDownloadCandidates.indices.contains(index) else {
            setFailed(message: "下载失败：无可用下载地址")
            return
        }
        activeDownloadIndex = index
        activeSession?.invalidateAndCancel()
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        activeSession = session
        let task = session.downloadTask(with: activeDownloadCandidates[index])
        task.resume()
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard session === activeSession else { return }
        if totalBytesExpectedToWrite > 0 {
            let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            DispatchQueue.main.async {
                self.downloadProgress = progress
                self.updateStatus = String(format: "正在下载更新包... %d%%", Int(progress * 100))
            }
        }
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard session === activeSession else { return }

        if let httpResponse = downloadTask.response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            let nextIndex = activeDownloadIndex + 1
            if activeDownloadCandidates.indices.contains(nextIndex) {
                DispatchQueue.main.async {
                    self.downloadProgress = 0.0
                }
                startDownload(at: nextIndex)
            } else {
                setFailed(message: "下载失败 (HTTP \(httpResponse.statusCode))")
            }
            return
        }

        DispatchQueue.main.async {
            self.updateStatus = "下载完成，正在准备安装..."
        }

        let fileManager = FileManager.default
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent("PasteFlowUpdate_\(UUID().uuidString)")
        try? fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true, attributes: nil)

        let dmgURL = tempDir.appendingPathComponent("PasteFlow.dmg")
        do {
            try fileManager.moveItem(at: location, to: dmgURL)
        } catch {
            setFailed(message: "文件移动失败")
            return
        }

        let scriptPath = tempDir.appendingPathComponent("install.sh").path
        let scriptContent = """
        #!/bin/bash
        sleep 1

        echo "Mounting DMG..."
        hdiutil attach "\(dmgURL.path)" -nobrowse -quiet -mountpoint /Volumes/PasteFlowUpdate

        if [ -d "/Volumes/PasteFlowUpdate/PasteFlow.app" ]; then
            echo "Copying to Applications..."
            rm -rf /Applications/PasteFlow.app
            cp -R /Volumes/PasteFlowUpdate/PasteFlow.app /Applications/
            xattr -cr /Applications/PasteFlow.app 2>/dev/null || true
        fi

        echo "Unmounting DMG..."
        hdiutil detach /Volumes/PasteFlowUpdate -quiet -force 2>/dev/null || true

        echo "Relaunching app..."
        open /Applications/PasteFlow.app

        echo "Cleaning up..."
        rm -rf "\(tempDir.path)"
        """

        do {
            try scriptContent.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            var attributes = try fileManager.attributesOfItem(atPath: scriptPath)
            attributes[.posixPermissions] = NSNumber(value: 0o755)
            try fileManager.setAttributes(attributes, ofItemAtPath: scriptPath)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [scriptPath]
            try proc.run()

            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
        } catch {
            setFailed(message: "安装脚本执行失败")
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard session === activeSession, let error else { return }
        let nextIndex = activeDownloadIndex + 1
        if activeDownloadCandidates.indices.contains(nextIndex) {
            DispatchQueue.main.async {
                self.downloadProgress = 0.0
            }
            startDownload(at: nextIndex)
        } else {
            setFailed(message: "下载失败: \(error.localizedDescription)")
        }
    }

    private func setFailed(message: String) {
        DispatchQueue.main.async {
            self.isChecking = false
            self.isDownloading = false
            self.updateStatus = message
        }
    }

    // Returns true if latest > current
    public static func compareVersions(latest: String, current: String) -> Bool {
        let latestParts = latest.split(separator: ".").compactMap { Int($0) }
        let currentParts = current.split(separator: ".").compactMap { Int($0) }

        let count = max(latestParts.count, currentParts.count)

        for i in 0..<count {
            let l = i < latestParts.count ? latestParts[i] : 0
            let c = i < currentParts.count ? currentParts[i] : 0
            if l > c { return true }
            if l < c { return false }
        }
        return false
    }
}
