# 银月 · Yinyue Voice

**让 Codex / Claude Code 在结束回复后，用本地语音读出主要结果。**

Qwen3-TTS + MLX，面向 Apple Silicon Mac。支持预设音色、参考录音克隆、可选降噪、自定义开场称呼。首次下载模型后，语音合成完全离线，无需语音 API Key。

## [下载银月播报 0.4.0 · macOS Apple Silicon](https://github.com/zcluster/yinyue-voice/releases/download/v0.4.0/Yinyue-Voice-0.4.0-macOS-arm64.zip)

适用于 **M 系列 Mac，macOS 14 或更高版本**。建议 16 GB 以上统一内存，为基础安装预留至少 6 GB 磁盘空间。无需先安装 Python、Homebrew、Git 或 Xcode。

1. 下载并解压 ZIP，把 **银月播报.app** 拖进“应用程序”，双击打开。可在 [版本页](https://github.com/zcluster/yinyue-voice/releases/tag/v0.4.0) 获取 SHA-256 校验值。
2. 点击菜单栏的月亮，选择 **安装并设置**。首次联网获取 uv、Python 3.13、依赖及约 3.1 GB 的 Qwen3-TTS Base 8bit 模型。已有的完整模型可复用。应用已附带银月降噪参考录音和逐字稿。
3. 在 **客户端音色与接入** 中点击 Codex 或 Claude Code 旁的 **接入**。应用仅为你选择的客户端配置 Stop hook，并备份已有设置。打开客户端的 `/hooks` 检查并按要求信任该命令，重新打开会话。若已有其他位置的银月 hook 或播报规则，请先移除旧接入以免重复。
4. 点击音色右侧的播放键试听。首次试听会用本机模型合成并缓存几秒钟的样本。点名称切换全局默认音色，右键菜单栏图标可快速静音或恢复。

> 本版本采用本机临时签名（ad hoc），尚无 Apple Developer ID 签名和公证。若 macOS 无法验证开发者，请先核对下载来源与校验值，并参阅 [Apple 关于安全打开 App 的说明](https://support.apple.com/zh-cn/102445)。不要关闭系统安全保护。

<img src="docs/connect.png" alt="首次接入 Codex 或 Claude Code" width="344"> <img src="docs/panel.png" alt="给 Codex 和 Claude Code 分别选择银月和 Serena" width="344">

## 给两个客户端选不同的声音

点击菜单栏月亮，展开 **客户端音色与接入**，分别使用 Codex 和 Claude Code 旁边的下拉菜单。比如让 Codex 使用银月，Claude Code 使用 Serena。需要预设时，先点击“添加 Serena 和 Vivian”，也可选择你在本机导入的音色。

- **跟随默认** 会随着顶部的全局默认音色一起切换。明确选择某个名字后，该客户端会固定使用它，即使它和当前默认同名。选回“跟随默认”即可取消固定。
- 各自的选择立即保存，下次开始合成时生效。可以在接入前先选音色。总开关控制两个客户端，静音时也能调整偏好和主动试听。
- **从 0.3 升级** 时退出旧应用，替换 App 后打开并点击“安装并设置”，完整模型会复用。没有单独指定时延续原来的默认音色。若两个旧版 hook 共享一条命令，在标为“待更新”的行点击“更新”，再到相应客户端用 `/hooks` 核对并重开会话。只有一条旧版 hook 时可自动识别。
- 通过命令行安装 hook 的用户可重新运行 `uv run yinyue integrate codex` 和 `uv run yinyue integrate claude` 更新已接入的客户端，程序只替换当前安装的命令。使用规则模式时，请在对应命令中加上 `--client codex` 或 `--client claude`。

**使用提示**

- 默认用银月，以“主人，”开场。需要 Serena 和 Vivian 时，点击 **添加 Serena 和 Vivian**，两者共用额外约 3.1 GB 的可选模型。个人录音请通过下方命令行导入，重新打开面板即可看到新音色。
- App 与 0.4 版命令行共用 `~/.local/share/yinyue-voice/config.json`。关闭播报会停止当前播放并取消排队的任务。正在合成的任务可能继续计算至结束，但不会播放。主动试听和导出文件仍可用。**退出面板会保留当前播报设置。**
- 登录启动可选。安装失败时查看面板中的“日志”并重试。安装过程需要能访问 GitHub、PyPI 和 Hugging Face。合成时模型只从本地加载。
- 从 CLI 切换到 App 时，先使用旧版本的 `integrate … --remove` 移除原来安装的 hook。应用将独立的 Python 环境放在数据目录的 `app/`，可保留已下载模型、音色与设置。自定义路径的用户请确保应用与 CLI 的 `YINYUE_HOME`、`CODEX_HOME` 一致。Finder 启动的 App 通常使用默认路径。
- 卸载时先在 **客户端音色与接入** 中移除相应 hook，取消登录启动，退出并移走 App。数据目录保留模型和个人音色，需要时自行备份后清理。移走 App 本身不会停用 hook。

## 命令行安装（可选）

要求：Apple M 系列芯片、macOS、Python 3.12/3.13、[uv](https://docs.astral.sh/uv/)。建议 16GB 以上统一内存，至少预留 6GB 空间；这是部署建议，不是模型官方最低配置。

```bash
git clone https://github.com/zcluster/yinyue-voice.git
cd yinyue-voice
uv sync --locked
uv run yinyue setup
printf '主要工作已经完成，详细结果请查看聊天。' > /tmp/yinyue-demo.txt
uv run yinyue speak --file /tmp/yinyue-demo.txt
```

`setup` 使用代码中固定的模型版本，下载约 3.1GB 的 Base 1.7B 8bit 模型，并配置安装包自带的银月音色。参考 WAV 约 0.82MB，不需要额外安装 FFmpeg。仅下载模型时联网；不会上传待播报文字。需要移到无网机器时，应先在目标兼容环境完成依赖、模型下载和一次试听。

## 通过命令行接入 Codex 或 Claude Code

```bash
# 选择一个，也可以给两个客户端分别安装
uv run yinyue integrate codex
uv run yinyue integrate claude
```

安装器仅向 `~/.codex/hooks.json` 或 `~/.claude/settings.json` 合并一个 `Stop` hook，保留其他设置，每次修改创建时间戳备份。重复安装不会追加重复项。Codex 遵循 `CODEX_HOME`。

**安装后打开客户端的 `/hooks` 检查并按客户端要求信任此 hook，然后重新打开会话。** Codex 未信任的 hook 会被跳过。Claude Code 的审批、管理策略和环境设置也可能限制 hook。安装命令本身不绕过信任流程。

安装器记录当前 Python 环境和源码的绝对路径：请保留本仓库及 `.venv`，不要随意移动；移动后先在旧位置卸载，再在新位置安装。

卸载接入（模型和音色保留）：

```bash
uv run yinyue integrate codex --remove
uv run yinyue integrate claude --remove
```

本项目针对 **本机执行的 Codex / Claude Code**。不是 Claude 网页端、手机端或远程容器的扬声器插件。暂不支持 Intel Mac、Windows、Linux 的语音推理；普通测试可在 Linux 运行。

## 自动播报到底读什么？

- 读取 `Stop` 事件中的 `last_assistant_message`，不扫描聊天数据库。
- 清理代码块、Markdown、链接和常见文件路径，再截取前 140 字。**这是确定性文本清理与截短，不是另一个大模型生成的语义摘要。** 建议让助手最终答复的开头先说明结论。
- 只处理主 `Stop`，忽略 `SubagentStop`；跳过 `stop_hook_active`、仍有后台任务或定时唤醒的事件（字段缺失时无法判断后台任务）。
- 成功、失败、缺信息都会按实际最终回复播报，不把失败改成“成功”。用户打断、进程崩溃或没有最终回复的事件不保证播报。
- 同时完成的任务串行播放；模型每次按需加载，播放结束退出。合成与排队会带来等待。
- hook 总是返回空 JSON，不要求 agent 继续，不把音频失败变成任务失败。错误写入客户端 hook 日志可见的 stderr。

**只选择一种接入模式，避免重复：** 若已有 AGENTS.md / CLAUDE.md 的“结束时手动播报”规则，先移除该规则再启用 hook。其他工具的 Stop hook 可能在本 hook 运行后要求继续，所以这里表示一次回复结束，不保证整个多轮目标已经完成。

### 可选：助手自己撰写口语摘要

如果更希望助手先写真正的 1–3 句中文摘要，可以不安装 hook，采用 [规则模式](docs/rule-mode.md)。规则模式和本仓库的原始使用方式相同，但依赖助手遵循指令，不能保证每次都调用。

## 导入参考录音并降噪

安装 [FFmpeg](https://ffmpeg.org/)（例如 `brew install ffmpeg`），准备清晰的 10–20 秒单人人声及**准确逐字稿**，无需训练。新安装默认已下载 Base 8bit 模型，导入其他音色不需要再下载另一份 Base 模型。

```bash
uv run yinyue setup --clone
uv run yinyue voice 我的音色 --audio /绝对路径/录音.m4a --transcript /绝对路径/逐字稿.txt --denoise
uv run yinyue speak --file /tmp/yinyue-demo.txt
```

导入后自动设为默认音色；同名档案不覆盖。`--denoise` 使用保守的 FFmpeg FFT 降噪，不会上传录音；伴奏、混响未必能去净，过度处理也可能改变音色。程序保留原文件所在位置，将转换后的 24kHz 单声道人声与逐字稿存入自己的数据目录。只导入你自己或获得授权的录音。

内置银月素材位于 `yinyue_assets/`，与源码、wheel 和 sdist 一起分发。导入其他录音请使用不同名字。

### 旧版本升级与可选预设

```bash
git pull
uv sync --locked
uv run yinyue setup --yinyue
```

`--yinyue` 明确选择内置银月，适用于之前默认 Serena 或自定义音色的安装。普通 `setup` 会保留旧配置的默认音色，防止升级时意外覆盖个人选择。原有 hook 路径不变时无需重装。

想另外试用 Serena：`uv run yinyue setup --preset`，再运行 `uv run yinyue speak --file /tmp/yinyue-demo.txt --voice Serena`。这会额外下载约 3.1GB CustomVoice 模型。`setup --clone` 保留为 Base 下载的兼容别名。

## 配置与命令

默认数据在 `~/.local/share/yinyue-voice/`；可通过 `YINYUE_HOME` 改路径。安装 hook 时会保存当前数据路径。**你自行导入的录音和配置不应提交到 Git；本仓库只明确发布内置银月素材。**

下面的 `config.json` 示例将 Codex 固定为银月，Claude Code 固定为 Serena（需已安装预设模型）。删除 `client_voices` 中的任意一项，即可让该客户端跟随全局默认。

```json
{
  "enabled": true,
  "default": "银月",
  "client_voices": {"codex": "银月", "claude": "Serena"},
  "prefix": "主人，",
  "max_chars": 140,
  "voices": {
    "银月": {"mode": "clone", "audio": "/数据目录/bundled/yinyue/reference.wav", "transcript": "/数据目录/bundled/yinyue/transcript.txt"},
    "Serena": {"mode": "preset", "speaker": "serena"},
    "Vivian": {"mode": "preset", "speaker": "vivian"}
  }
}
```

将 `prefix` 改成空字符串可关闭称呼，或换成喜欢的开场词。已有称呼不会重复添加。修改 `default` 选择已导入音色；程序下次调用即读取新配置。

```bash
# 使用对应客户端的音色
uv run yinyue speak --file /tmp/yinyue-demo.txt --client codex
uv run yinyue speak --file /tmp/yinyue-demo.txt --client claude
# --voice 优先于 --client，只对本次生效
uv run yinyue speak --file /tmp/yinyue-demo.txt --voice Serena
# 只生成 WAV，不播放；不会覆盖已有文件
uv run yinyue speak --file /tmp/yinyue-demo.txt --output /tmp/new-preview.wav
```

模型、录音与生成音频均保存在本机，不启动监听端口、不安装常驻服务。清理时先卸载 hooks，再删除项目和数据目录；不要删除其他客户端的设置文件。

## 验证与排错

```bash
uv run python -m unittest discover -s tests -v
```

- **没有声音：** 先直接运行 `speak`，再检查系统音量、客户端 `/hooks` 信任状态、hook stderr、安装记录的路径及数据目录。
- **重复播报：** 检查是否同时存在手动规则和 Stop hook，或多个安装位置；从对应旧安装目录运行 `integrate ... --remove`。
- **模型下载停滞：** 可运行 `HF_HUB_DISABLE_XET=1 uv run yinyue setup`（克隆版再加 `--clone`）。不需要把 Hugging Face Token 写进脚本。
- **缺模型：** 银月及其他导入音色运行 `setup`，Serena 和 Vivian 运行 `setup --preset`。推理强制离线，不会偷偷补下载。
- **合成慢/内存紧张：** 缩短 `max_chars`、关闭其他大型模型。安装器的 hook 超时为 300 秒，队列过长可能被客户端终止。
- **旧客户端没有 `last_assistant_message`：** hook 会静默跳过，升级客户端或使用规则模式；不回退读取其他聊天记录。

测试覆盖与实测结果见 [VALIDATION.md](VALIDATION.md)。Claude Code 接入格式与合成分别验证；不把模拟事件测试声称为完整客户端会话测试。

## 从源码构建 Mac 应用

在 Apple Silicon Mac 上使用 Swift 6 与 macOS 15 或更新 SDK，在仓库根目录执行以下命令。运行时最低系统为 macOS 14。

```bash
./macos/check.sh
./macos/build.sh
```

面板测试使用临时配置。构建脚本只复制列明的项目资源，输出 ZIP 到 `dist/`，不读取本机音色目录。前端源码在 [macos/Sources](macos/Sources)，首次安装逻辑见 [bootstrap.sh](macos/bootstrap.sh)。

## 上游与许可

代码采用 [MIT](LICENSE)。随附的唯一人声素材为银月降噪参考音频及其逐字稿。模型与依赖保留各自许可。

- [Qwen3-TTS 官方](https://github.com/QwenLM/Qwen3-TTS) · [MLX-Audio](https://github.com/Blaizzy/mlx-audio)
- [CustomVoice 8bit 模型](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit) · [Base 8bit 模型](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit)
- [Codex 官方 Hooks 文档](https://learn.chatgpt.com/docs/hooks) · [Claude Code 官方 Hooks 文档](https://code.claude.com/docs/en/hooks)

灵感来自此前使用的 [lucastononro/notify](https://github.com/lucastononro/notify)。这里的实现使用本地 Qwen3-TTS，未复制该项目代码或音频。
