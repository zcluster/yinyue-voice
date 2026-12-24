import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI

@MainActor
final class PanelState: ObservableObject {
    @Published private(set) var config: VoiceSettings?
    @Published private(set) var playing: String?
    @Published private(set) var login: SMAppService.Status = .notRegistered
    @Published private(set) var warning: String?
    @Published private(set) var busy: String?
    @Published private(set) var ready = false
    @Published private(set) var connections: [Client: Client.Connection] = [:]
    @Published var showClients = true
    var didChange: (() -> Void)?
    private var player: AVAudioPlayer?
    private var endPreview: Task<Void, Never>?
    private var pending: String?
    private var job: Process?
    let folder: URL
    var runtime: URL { folder.appendingPathComponent("app") }
    var log: URL { folder.appendingPathComponent("app.log") }
    var python: URL { runtime.appendingPathComponent(".venv/bin/python") }
    var script: URL { runtime.appendingPathComponent("yinyue.py") }
    init(folder: URL = VoiceSettings.root) { self.folder = folder }
    var enabled: Bool { config?.enabled ?? false }
    var status: String {
        guard ready, let config else { return "首次设置" }
        guard config.enabled else { return "任务播报已关闭" }
        return "播报已开启 · 默认 " + config.selected
    }
    func reload() {
        login = SMAppService.mainApp.status
        let fm = FileManager.default
        warning = nil
        config = try? VoiceSettings(folder: folder)
        if config == nil && fm.fileExists(atPath: folder.appendingPathComponent("config.json").path) {
            warning = VoiceSettings.Issue.malformed.errorDescription
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.4.0"
        let installed = try? String(contentsOf: runtime.appendingPathComponent("version.txt"), encoding: .utf8)
        let command = try? String(contentsOf: runtime.appendingPathComponent("command.txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        ready = installed?.trimmingCharacters(in: .whitespacesAndNewlines) == version
            && fm.isExecutableFile(atPath: python.path) && fm.isReadableFile(atPath: script.path)
            && config?.modelReady("base") == true && command?.isEmpty == false
        if ready, let command {
            for client in Client.allCases {
                connections[client] = client.check(client.file, command: command)
            }
        }
        // A single legacy command can be matched without changing the client config.
        let legacy = connections.filter { $0.value == .legacy }
        if legacy.count == 1, let client = legacy.keys.first { connections[client] = .connected }
        didChange?()
    }

    func save(enabled: Bool? = nil, voice: String? = nil, client: Client? = nil) {
        stopPreview()
        do {
            guard let config else { throw VoiceSettings.Issue.malformed }
            self.config = try config.saving(enabled: enabled, voice: voice, client: client)
            warning = nil
            didChange?()
        } catch {
            reload()
            warning = (error as? VoiceSettings.Issue)?.errorDescription ?? "无法保存，请检查配置文件的写入权限。"
        }
    }

    func setLogin(_ on: Bool) {
        if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems(); return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            warning = nil
        } catch { warning = "请在系统设置的“登录项”中调整。" }
        login = SMAppService.mainApp.status
    }

    func setup() {
        guard let file = Bundle.main.url(forResource: "bootstrap", withExtension: "sh") else {
            warning = "安装文件缺失，请重新下载应用。"
            return
        }
        launch("正在安装环境和银月模型…", [file.path], bootstrap: true) { self.showClients = true }
    }

    func presets() {
        launch("正在下载预设模型…", ["setup", "--preset", "--reuse"])
    }

    func integrate(_ client: Client) {
        let remove = connections[client] == .connected
        launch("正在更新 " + client.name + "…", ["integrate", client.rawValue] + (remove ? ["--remove"] : []))
    }

    private func launch(_ title: String, _ arguments: [String], bootstrap: Bool = false,
                        success: @escaping @MainActor () -> Void = {}) {
        guard job == nil else { return }
        let process = Process()
        process.executableURL = bootstrap ? URL(fileURLWithPath: "/bin/bash") : python
        process.arguments = bootstrap ? arguments : ["-B", script.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["YINYUE_HOME"] = folder.path
        environment["PYTHONUNBUFFERED"] = "1"
        environment["HF_HUB_DISABLE_TELEMETRY"] = "1"
        environment.removeValue(forKey: "PYTHONPATH")
        environment.removeValue(forKey: "PYTHONHOME")
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try Data().write(to: log, options: .atomic)
            let output = try FileHandle(forWritingTo: log)
            defer { try? output.close() }
            process.standardOutput = output
            process.standardError = output
            process.currentDirectoryURL = folder
            process.terminationHandler = { [weak self] result in
                let ok = result.terminationStatus == 0
                Task { @MainActor in
                    guard let self else { return }
                    self.job = nil
                    self.busy = nil
                    self.reload()
                    if ok { success() }
                    else { self.warning = "操作未完成，请查看日志后重试。" }
                }
            }
            try process.run()
            job = process
            busy = title
            warning = nil
        } catch { warning = "无法启动，请检查目录权限并重新安装。" }
    }

    func stopPreview() {
        pending = nil
        endPreview?.cancel()
        endPreview = nil
        player?.stop()
        player = nil
        playing = nil
    }

    func preview(_ name: String) {
        let same = playing == name
        stopPreview()
        guard !same, let url = config?.sample(name) else { return }
        if FileManager.default.fileExists(atPath: url.path) { play(url, name); return }
        pending = name
        launch("正在本机生成 " + name + " 试听…", ["preview", name]) {
            if self.pending == name { self.play(url, name) }
        }
    }

    private func play(_ url: URL, _ name: String) {
        guard let audio = try? AVAudioPlayer(contentsOf: url), audio.play() else {
            warning = "未能播放试听，请检查声音输出。"
            return
        }
        player = audio
        playing = name
        warning = nil
        endPreview = Task { [weak self] in
            try? await Task.sleep(for: .seconds(audio.duration + 0.1))
            if !Task.isCancelled { self?.stopPreview() }
        }
    }
}
