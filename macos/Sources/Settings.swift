import Foundation

struct VoiceSettings {
    enum Issue: LocalizedError {
        case malformed, unavailable
        var errorDescription: String? {
            switch self {
            case .malformed: return "无法读取音色配置，请检查 config.json。"
            case .unavailable: return "这个音色缺少模型或录音文件。"
            }
        }
    }
    static let root: URL = {
        if let path = ProcessInfo.processInfo.environment["YINYUE_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/yinyue-voice")
    }()
    let folder: URL
    private var json: [String: Any]
    private let profiles: [String: [String: Any]]
    var enabled: Bool { json["enabled"] as? Bool ?? true }
    var selected: String { json["default"] as! String }
    var names: [String] {
        let order = ["银月", "Serena", "Vivian"]
        return order.filter { profiles[$0] != nil } + profiles.keys.filter { !order.contains($0) }.sorted()
    }
    init(folder: URL = Self.root) throws {
        self.folder = folder
        let data = try Data(contentsOf: folder.appendingPathComponent("config.json"))
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profiles = object["voices"] as? [String: [String: Any]],
              let name = object["default"] as? String, profiles[name] != nil,
              object["enabled"] == nil || object["enabled"] is Bool else { throw Issue.malformed }
        self.json = object
        self.profiles = profiles
    }
    func modelReady(_ kind: String) -> Bool {
        let root = folder.appendingPathComponent("model-" + kind)
        return ["config.json", "model.safetensors", "tokenizer_config.json", "vocab.json",
                "speech_tokenizer/config.json", "speech_tokenizer/model.safetensors"].allSatisfy {
            FileManager.default.isReadableFile(atPath: root.appendingPathComponent($0).path)
        }
    }
    func isPreset(_ name: String) -> Bool { profiles[name]?["mode"] as? String == "preset" }
    func canUse(_ name: String) -> Bool {
        guard let entry = profiles[name] else { return false }
        if isPreset(name) { return entry["speaker"] is String && modelReady("preset") }
        guard let recording = entry["audio"] as? String, let script = entry["transcript"] as? String else { return false }
        return modelReady("base") && [recording, script].allSatisfy { FileManager.default.isReadableFile(atPath: $0) }
    }
    func sample(_ name: String) -> URL? {
        guard profiles[name] != nil, !name.contains("/"), !name.hasPrefix(".") else { return nil }
        return folder.appendingPathComponent("previews").appendingPathComponent(name + ".wav")
    }

    func overrideVoice(_ client: Client) -> String? {
        guard let name = (json["client_voices"] as? [String: Any])?[client.rawValue] as? String,
              profiles[name] != nil else { return nil }
        return name
    }

    func saving(enabled: Bool? = nil, voice: String? = nil, client: Client? = nil) throws -> VoiceSettings {
        var fresh = try VoiceSettings(folder: folder)
        if let name = voice, !fresh.canUse(name) { throw Issue.unavailable }
        if let client {
            var choices = fresh.json["client_voices"] as? [String: Any] ?? [:]
            if let voice { choices[client.rawValue] = voice }
            else { choices.removeValue(forKey: client.rawValue) }
            fresh.json["client_voices"] = choices.isEmpty ? nil : choices
        } else if let voice { fresh.json["default"] = voice }
        if let enabled {
            if enabled && !fresh.canUse(fresh.selected) { throw Issue.unavailable }
            if !enabled { fresh.json["muteID"] = UUID().uuidString }
            fresh.json["enabled"] = enabled
        }
        var data = try JSONSerialization.data(withJSONObject: fresh.json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        data.append(10)
        try data.write(to: folder.appendingPathComponent("config.json"), options: .atomic)
        return fresh
    }
}

enum Client: String, CaseIterable {
    case codex, claude
    var name: String { self == .codex ? "Codex" : "Claude Code" }
    var file: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if self == .claude { return home.appendingPathComponent(".claude/settings.json") }
        let root = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(".codex")
        return root.appendingPathComponent("hooks.json")
    }
    enum Connection { case connected, legacy, otherInstall, missing, malformed }
    func check(_ file: URL, command: String) -> Connection {
        guard FileManager.default.fileExists(atPath: file.path) else { return .missing }
        guard let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .malformed }
        guard let hooks = object["hooks"] as? [String: Any],
              let groups = hooks["Stop"] as? [[String: Any]] else { return .missing }
        let commands = groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
        if commands.contains(command + " --client " + rawValue) { return .connected }
        if commands.contains(command) { return .legacy }
        if commands.contains(where: { $0.contains("YINYUE_HOME=") && $0.contains("yinyue.py") && ($0.hasSuffix(" hook") || $0.contains(" hook --client ")) }) {
            return .otherInstall
        }
        return .missing
    }
}
