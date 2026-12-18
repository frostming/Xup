import Foundation

/// Pi 按完整 source 更新包。只管理用户范围，避免受启动 Xup 的项目影响。
struct PiExtensions {
    let source: String
    let path: String
    let executable: String?

    static var directory: URL {
        URL(fileURLWithPath: Shell.environment["PI_CODING_AGENT_DIR"] ?? Shell.home + "/.pi/agent")
    }

    static var candidates: [String] {
        (Shell.environment["PATH"] ?? "").split(separator: ":").compactMap {
            let path = "\($0)/pi"
            guard path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path),
                  !URL(fileURLWithPath: path).resolvingSymlinksInPath().path.contains("/onepm/") else { return nil }
            return path
        }
    }

    static var available: Bool {
        FileManager.default.fileExists(atPath: directory.path) || !candidates.isEmpty
    }

    var npm: Bool { source.hasPrefix("npm:") }
    var git: Bool { source.hasPrefix("git:") || source.hasPrefix("https://") }
    var name: String { npm ? String(source.dropFirst(4)) : (path as NSString).lastPathComponent }
    var detail: String { "Pi Agent · " + (npm ? "npm" : git ? "Git" : "本地扩展") }
    var version: String {
        let url = URL(fileURLWithPath: path).appendingPathComponent("package.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "?" }
        return json["version"] as? String ?? "?"
    }
    var entry: InstalledEntry { InstalledEntry(name: "pi/" + source, detail: detail, version: version) }

    var updateCommand: [String]? {
        guard let executable else { return nil }
        if npm {
            guard name.range(of: #"^(@[\w.-]+/)?[\w][\w.-]*$"#, options: .regularExpression) != nil else { return nil }
        } else if !git || source.contains("@") {
            return nil
        }
        return [executable, "update", source]
    }

    static func packages(_ text: String, executable: String) -> [PiExtensions] {
        var user = false
        var source: String?
        var result: [PiExtensions] = []
        for line in Shell.stripANSI(text).components(separatedBy: .newlines) where !line.isEmpty {
            let value = line.trimmingCharacters(in: .whitespaces)
            if !line.hasPrefix(" ") {
                user = value.hasPrefix("User packages")
                source = nil
            } else if user, line.hasPrefix("    "), let key = source, value.hasPrefix("/") {
                result.append(Self(source: key, path: value, executable: executable))
                source = nil
            } else if user {
                source = value.hasSuffix(" (filtered)") ? String(value.dropLast(" (filtered)".count)) : value
            }
        }
        return result
    }

    static func list(executables: [String] = candidates, log: @escaping Logger) async -> [String: PiExtensions] {
        var result: [String: PiExtensions] = [:]
        let dir = directory.appendingPathComponent("extensions")
        for file in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [] {
            guard ["ts", "js"].contains(file.pathExtension) || ["index.ts", "index.js", "package.json"].contains(where: {
                FileManager.default.fileExists(atPath: file.appendingPathComponent($0).path)
            }) else { continue }
            let key = "local/" + file.lastPathComponent
            result[key] = Self(source: key, path: file.path, executable: nil)
        }
        for exe in executables {
            // pi 也可能是其他包管理器的同名命令。
            guard let help = try? await Shell.runChecked([exe, "--help"], timeout: 15, directory: "/"),
                  help.stdout.contains("pi install"), help.stdout.contains("pi update") else { continue }
            do {
                let output = try await Shell.runChecked([exe, "list"], timeout: 30, directory: "/")
                for pkg in packages(output.stdout, executable: exe) { result[pkg.source] = pkg }
            } catch { log("pi list 失败：\(error.localizedDescription)", true) }
            break
        }
        return result
    }

    static func check(_ keys: Set<String>, log: @escaping Logger) async -> [UpdateItem] {
        guard !keys.isEmpty else { return [] }
        let installed = await list(log: log)
        var items: [UpdateItem] = []
        for key in keys.sorted() {
            guard let pkg = installed[key] else {
                items.append(UpdateItem(kind: .plugin, name: key, detail: "Pi Agent", installed: "?", latest: nil,
                                        status: .unknown("未找到 Pi CLI 或已安装的扩展"), canUpdate: false, idSuffix: "pi/" + key))
                continue
            }
            items.append(await pkg.checkVersion())
        }
        return items
    }

    private func checkVersion() async -> UpdateItem {
        var current = version
        func item(_ status: ItemStatus, latest: String? = nil, enabled: Bool = false) -> UpdateItem {
            UpdateItem(kind: .plugin, name: name, detail: detail, installed: current, latest: latest,
                       status: status, canUpdate: enabled, idSuffix: "pi/" + source)
        }
        guard updateCommand != nil else {
            return item(.unknown(npm || git ? "指定了版本或不支持的来源" : "本地扩展，请手动更新"))
        }
        do {
            if npm {
                guard current != "?" else { return item(.unknown("无法读取已安装版本")) }
                let output = try await Shell.runChecked(["npm", "view", name, "version", "--json"], timeout: 30, directory: "/")
                let latest = try JSONDecoder().decode(String.self, from: Data(output.stdout.utf8))
                return item(VersionCompare.isNewer(latest, than: current) ? .outdated : .upToDate, latest: latest, enabled: true)
            }
            let git = ["git", "-C", path]
            let head = try await Shell.runChecked(git + ["rev-parse", "HEAD"], timeout: 10)
            let remote = try await Shell.runChecked(git + ["ls-remote", "--exit-code", "origin", "HEAD"], timeout: 30)
            let hash = head.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let latest = remote.stdout.split(whereSeparator: \.isWhitespace).first, latest.count == hash.count else {
                return item(.unknown("无法读取远端提交"))
            }
            current = String(hash.prefix(10))
            return item(hash == latest ? .upToDate : .outdated, latest: String(latest.prefix(10)), enabled: true)
        } catch { return item(.unknown(error.localizedDescription)) }
    }

    static func update(_ key: String, executables: [String] = candidates, log: @escaping Logger) async throws {
        guard let package = await list(executables: executables, log: log)[key], let command = package.updateCommand else {
            throw ShellError.failed(key, 1, "未找到可更新的 Pi 扩展")
        }
        if package.git {
            // Pi 会重置 Git 工作树，保护本地修改。
            let status = try await Shell.runChecked(["git", "-C", package.path, "status", "--porcelain"], timeout: 15)
            guard status.stdout.isEmpty else { throw ShellError.failed(key, 1, "扩展目录有未提交的修改") }
        }
        log("$ " + command.joined(separator: " "), false)
        let result = try await Shell.runChecked(command, timeout: 600, directory: "/", onOutput: log)
        if result.stdout.contains("was not updated") || result.stdout.contains("Skipped package updates") {
            throw ShellError.failed(key, 1, result.stdout)
        }
    }
}
