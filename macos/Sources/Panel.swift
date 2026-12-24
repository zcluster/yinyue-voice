import SwiftUI
import AppKit
import ServiceManagement

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

// A small night landscape, drawn at the current display scale.
struct NightSky: View {
    let enabled: Bool
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sky = Gradient(colors: enabled
                ? [Color(rgb: 0x172143), Color(rgb: 0x404889), Color(rgb: 0x898ee6)]
                : [Color(rgb: 0x1b2234), Color(rgb: 0x3b455a), Color(rgb: 0x80899f)])
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: w * 0.82, y: h * 1.22)))
            for i in 0..<56 {
                let x = CGFloat((i * 1597 + 37) % 383) / 383 * w
                let y = CGFloat((i * 191 + 29) % 137) / 137 * h * 0.86
                if (x < 182 && y > 14 && y < 74) || (x > w - 80 && y > 24 && y < 66) { continue }
                let d: CGFloat = i % 7 == 0 ? 2 : 1.15
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(i % 3 == 0 ? 0.78 : 0.45)))
            }
            for (i, points) in [
                [0.88, 0.79, 0.89, 0.84, 0.69, 0.79, 0.62, 0.72, 0.85, 0.72, 0.63],
                [0.75, 0.86, 0.81, 0.90, 0.73, 0.85, 0.84, 0.76, 0.70, 0.85, 0.78],
                [0.85, 0.81, 0.90, 0.92, 0.89, 0.95, 0.89, 0.82, 0.86, 0.75, 0.69]
            ].enumerated() {
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                for (j, v) in points.enumerated() { ridge.addLine(to: CGPoint(x: CGFloat(j) * w / 10, y: CGFloat(v) * h)) }
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(Color(rgb: [0xa6bafa, 0x545eac, 0x252e60][i]).opacity([0.38, 0.56, 0.78][i])))
            }
        }
        .accessibilityHidden(true)
    }
}

struct VoiceRow: View {
    @ObservedObject var state: PanelState
    let name: String
    @State private var over = false
    @State private var overPlay = false
    @Environment(\.colorScheme) var scheme
    var selected: Bool { state.config?.selected == name }
    var playing: Bool { state.playing == name }
    var available: Bool { state.config?.canUse(name) == true }
    var meta: (String, Color, String) {
        switch name {
        case "银月": return ("moon.stars.fill", Color(rgb: 0x7464dc), "本地克隆 · 降噪版")
        case "Serena": return ("leaf.fill", Color(rgb: 0xc45c72), "温柔 · 预设")
        case "Vivian": return ("sun.max.fill", Color(rgb: 0xcc7622), "明快 · 预设")
        default: return ("mic.fill", .secondary, "本地音色")
        }
    }
    var accent: Color { Color(rgb: scheme == .dark ? 0xb0a8ff : 0x6153c9) }
    var body: some View {
        HStack(spacing: 4) {
            Button {
                state.save(voice: name)
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: meta.0)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(meta.1.gradient, in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(available ? meta.2 : "音色文件缺失").font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.65))
                    }
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(accent)
                    }
                }.padding(.leading, 11).padding(.trailing, 6).frame(height: 57).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { over = $0 }
            .disabled(!available)
            .help("设为播报音色")
            .accessibilityLabel(name + (selected ? "，当前音色" : "，设为播报音色"))
            if available && state.config?.sample(name) != nil {
                Button {
                    state.preview(name)
                } label: {
                    Image(systemName: playing ? "stop.fill" : "play.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .offset(x: playing ? 0 : 0.8)
                        .foregroundStyle(playing ? .white : (selected || overPlay ? accent : Color.primary.opacity(0.72)))
                        .frame(width: 29, height: 29)
                        .background(playing ? Color(rgb: 0x6153c9) : (overPlay ? accent.opacity(0.20) : Color.primary.opacity(0.065)), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .disabled(state.busy != nil)
                .help(playing ? "停止试听" : "试听" + name + "，不切换音色")
                .accessibilityLabel(playing ? "停止试听" : "试听" + name)
                .onHover { overPlay = $0 }
            }
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(selected ? accent.opacity(0.11) : Color.primary.opacity(over ? 0.045 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? accent.opacity(0.34) : .clear, lineWidth: 1).allowsHitTesting(false))
    }
}

struct PowerSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Color(rgb: 0x1ec887) : Color(rgb: 0x484f63))
                .frame(width: 45, height: 26)
                .overlay(Capsule().stroke(.white.opacity(0.33), lineWidth: 1))
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(Color.white).shadow(color: .black.opacity(0.2), radius: 1, y: 1).padding(2.5)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isOn)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle("任务播报", isOn: configuration.$isOn).toggleStyle(.switch)
        }
    }
}

struct VoicePanel: View {
    @ObservedObject var state: PanelState
    @Environment(\.colorScheme) var scheme
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: !state.ready || state.enabled ? "moon.stars.fill" : "speaker.slash.fill")
                    .font(.system(size: 26, weight: .medium)).foregroundStyle(Color(rgb: 0xfff5d5))
                    .frame(width: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("银月播报").font(.system(size: 19, weight: .semibold))
                    Text(state.ready ? state.status : "本地语音 · Codex 与 Claude Code")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.94))
                }
                Spacer()
                if state.ready {
                    Toggle("任务播报", isOn: Binding(get: { state.enabled }, set: { state.save(enabled: $0) }))
                    .labelsHidden().toggleStyle(PowerSwitch())
                    .disabled(state.config == nil)
                    .help("开启或关闭任务播报")
                }
            }
            .padding(.horizontal, 21).padding(.bottom, 8)
            .foregroundStyle(.white).frame(height: 92)
            .background(NightSky(enabled: !state.ready || state.enabled))
            if !state.ready {
                VStack(alignment: .leading, spacing: 12) {
                    Text(state.config == nil ? "准备银月的声音" : "更新本地播报环境")
                        .font(.system(size: 16, weight: .semibold))
                    Text("首次安装会下载 Python、依赖和约 3.1 GB 的银月模型。完成后可离线播报。")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if state.busy == nil {
                        Button { state.setup() } label: {
                            Label("安装并设置", systemImage: "arrow.down.circle").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large).tint(Color(rgb: 0x6153c9))
                    }
                    Text("安装后再选择要接入的客户端。").font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 21).padding(.top, 18)
            } else if let config = state.config {
                HStack {
                    Text("播报音色").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "headphones")
                        Text(state.playing == nil ? "点击播放键试听" : "正在试听 " + (state.playing ?? ""))
                    }.font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.65))
                }.padding(.horizontal, 21).padding(.top, 15).padding(.bottom, 9)
                let names = config.names.filter { !config.isPreset($0) || config.modelReady("preset") }
                let rows = VStack(spacing: 3) {
                    ForEach(names, id: \.self) { name in VoiceRow(state: state, name: name) }
                }.padding(.horizontal, 12).padding(.vertical, 1)
                if names.count > 4 {
                    ScrollView { rows }.frame(height: 239)
                } else { rows }
                if !config.modelReady("preset") {
                    Button { state.presets() } label: {
                        HStack {
                            Image(systemName: "arrow.down.circle")
                            Text("添加 Serena 和 Vivian")
                            Spacer()
                            Text("约 3.1 GB").foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).font(.system(size: 12)).disabled(state.busy != nil)
                        .padding(.horizontal, 21).padding(.vertical, 9)
                }
                Divider().padding(.top, 8)
                ClientSection(state: state)
            }
            if let busy = state.busy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(busy).font(.callout)
                    Spacer()
                    Button("日志") { NSWorkspace.shared.open(state.log) }
                }.padding(.horizontal, 18).padding(.top, 12)
            }
            if let warning = state.warning {
                HStack {
                    Text(warning).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if FileManager.default.fileExists(atPath: state.log.path) {
                        Button("日志") { NSWorkspace.shared.open(state.log) }
                    }
                    Button("刷新") { state.reload() }
                }.padding(14)
            }
            Divider().padding(.top, 11)
            HStack(spacing: 8) {
                if state.login == .requiresApproval {
                    Button("在系统设置中允许登录启动 ↗") { SMAppService.openSystemSettingsLoginItems() }
                        .buttonStyle(.plain)
                } else {
                    Toggle("登录时启动", isOn: Binding(get: { state.login == .enabled }, set: { state.setLogin($0) }))
                        .toggleStyle(.checkbox).controlSize(.small)
                }
                Spacer()
                Button("退出") { NSApplication.shared.terminate(nil) }
                    .disabled(state.busy != nil).buttonStyle(.plain).help("退出菜单栏应用，保留播报设置")
            }.foregroundStyle(.primary.opacity(0.71)).font(.system(size: 12))
                .padding(.horizontal, 21).frame(height: 45)
        }
        .frame(width: 344)
        .background(Color(rgb: scheme == .dark ? 0x23242c : 0xfcfcff))
    }
}

struct ClientSection: View {
    @ObservedObject var state: PanelState
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { state.showClients.toggle() } label: {
                HStack {
                    Text("客户端接入").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    let count = state.connections.values.filter { $0 == .connected }.count
                    Text(count == 0 ? "选择客户端" : "已配置 \(count) 个")
                        .foregroundStyle(.secondary).font(.system(size: 12))
                    Image(systemName: state.showClients ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if state.showClients {
                ForEach(Client.allCases, id: \.self) { client in
                    HStack {
                        Text(client.name)
                        Spacer()
                        switch state.connections[client] ?? .missing {
                        case .connected:
                            Label("已配置", systemImage: "checkmark").font(.caption).foregroundStyle(.secondary)
                            Button("移除") { state.integrate(client) }
                        case .missing:
                            Button("接入") { state.integrate(client) }
                        case .otherInstall:
                            Text("请先移除旧版接入").font(.caption)
                        case .malformed:
                            Text("配置文件无法读取").font(.caption)
                        }
                    }.controlSize(.small).disabled(state.busy != nil)
                }
                Text("接入会备份并更新客户端的 Stop hook。请在客户端用 /hooks 查看并信任，再重开会话。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.horizontal, 21).padding(.top, 11)
    }
}
