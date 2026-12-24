import AppKit
import SwiftUI

@MainActor
func snapshot(_ state: PanelState, _ scheme: ColorScheme, _ name: String) throws {
    let view = NSHostingView(rootView: VoicePanel(state: state).environment(\.colorScheme, scheme))
    view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    let size = view.fittingSize
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = view.appearance
    window.contentView = view
    view.frame = NSRect(origin: .zero, size: size)
    view.layoutSubtreeIfNeeded()
    window.display()
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("bitmap unavailable") }
    view.cacheDisplay(in: view.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
    print(name, size)
}

@MainActor
func run() throws {
    _ = NSApplication.shared
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("Voice settings " + UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: dir) }
    func fixture(_ name: String, _ content: String = "") throws {
        let url = dir.appendingPathComponent(name)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
    }
    let state = PanelState(folder: dir)
    state.reload()
    precondition(!state.ready)
    try snapshot(state, .light, "setup")
    try fixture("app/version.txt", "0.4.0")
    try fixture("app/command.txt", "fixture")
    try fixture("app/yinyue.py")
    try fm.createDirectory(at: dir.appendingPathComponent("app/.venv/bin"), withIntermediateDirectories: true)
    try fm.createSymbolicLink(atPath: dir.appendingPathComponent("app/.venv/bin/python").path, withDestinationPath: "/usr/bin/true")
    let file = dir.appendingPathComponent("config.json")
    let object: [String: Any] = ["default": "银月", "prefix": "你好，", "voices": [
        "银月": ["mode":"clone", "audio":file.path, "transcript":file.path],
        "Serena": ["mode":"preset", "speaker":"serena"],
        "Vivian": ["mode":"preset", "speaker":"vivian"]
    ]]
    try JSONSerialization.data(withJSONObject: object).write(to: file)
    for model in ["base", "preset"] {
        for part in ["config.json", "model.safetensors", "tokenizer_config.json", "vocab.json",
                     "speech_tokenizer/config.json", "speech_tokenizer/model.safetensors"] {
            try fixture("model-" + model + "/" + part)
        }
        state.reload()
        precondition(state.ready && state.enabled)
        state.showClients = true
        if model == "base" {
            state.save(voice: "Serena")
            precondition(state.warning != nil && state.config?.selected == "银月")
            state.reload()
            state.save(voice: "Serena", client: .claude)
            precondition(state.warning != nil && state.config?.overrideVoice(.claude) == nil)
            state.reload()
            try snapshot(state, .light, "connect")
        }
    }
    precondition(state.config!.overrideVoice(.codex) == nil && state.config!.overrideVoice(.claude) == nil)
    state.save(voice: "银月", client: .codex)
    state.save(voice: "Serena", client: .claude)
    state.reload()
    precondition(state.config!.overrideVoice(.codex) == "银月")
    precondition(state.config!.overrideVoice(.claude) == "Serena")
    try snapshot(state, .light, "separate")
    state.save(enabled: false)
    state.save(voice: "Vivian")
    state.save(client: .codex)
    let changed = try VoiceSettings(folder: dir)
    precondition(!changed.enabled && changed.selected == "Vivian")
    precondition(changed.overrideVoice(.codex) == nil && changed.overrideVoice(.claude) == "Serena")
    state.save(voice: "不存在", client: .claude)
    precondition(state.warning != nil && state.config!.overrideVoice(.claude) == "Serena")
    state.save(client: .claude)
    state.save(voice: "银月")
    state.save(enabled: true)
    precondition(state.config!.overrideVoice(.claude) == nil && state.enabled)
    print("Independent client voice choices, muted editing and reset passed")
    state.showClients = false
    precondition(state.config!.names == ["银月", "Serena", "Vivian"])
    try snapshot(state, .light, "panel")
    state.save(enabled: false)
    state.save(voice: "Vivian")
    let saved = try VoiceSettings(folder: dir)
    precondition(!saved.enabled && saved.selected == "Vivian")
    let fields = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    precondition(fields["muteID"] != nil && fields["prefix"] as? String == "你好，")
    try snapshot(state, .dark, "muted")
    state.save(enabled: true)
    precondition(state.enabled && state.config?.selected == "Vivian")
    try fixture("config.json", "invalid")
    state.save(enabled: false)
    let check = try String(contentsOf: file, encoding: .utf8)
    precondition(check == "invalid" && !state.ready)
    precondition(Client.codex.check(file, command: "fixture") == .malformed)
    try fixture("hooks.json", #"{"hooks":{"Stop":[{"hooks":[{"command":"env YINYUE_HOME=example python yinyue.py hook"}]}]}}"#)
    let hooks = dir.appendingPathComponent("hooks.json")
    precondition(Client.codex.check(hooks, command: "fixture") == .otherInstall)
    precondition(Client.codex.check(hooks, command: "env YINYUE_HOME=example python yinyue.py hook") == .legacy)
    try fixture("hooks.json", #"{"hooks":{"Stop":[{"hooks":[{"command":"fixture --client codex"}]}]}}"#)
    precondition(Client.codex.check(hooks, command: "fixture") == .connected)
    precondition(Client.claude.check(hooks, command: "fixture") != .connected)
    print("Menu checks passed")
}
try run()
