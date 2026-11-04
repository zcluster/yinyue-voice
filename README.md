# 银月 · Yinyue Voice

**让 Codex / Claude Code 在结束回复后，用本地语音读出主要结果。**

Qwen3-TTS + MLX，面向 Apple Silicon Mac。支持预设音色、参考录音克隆、可选降噪、自定义开场称呼。首次下载模型后，语音合成完全离线，无需语音 API Key。

> **0.2 起内置银月降噪参考音频和准确逐字稿**，全新安装默认使用银月，以“主人，”开场。无需自行录音或重新降噪。ZC 本人音色、原始 M4A 和其他私人录音不发布；3.1GB Base 模型由安装命令单独下载。

## 快速开始：直接使用银月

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

## 接入 Codex 或 Claude Code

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

下载一次模型后生成的 `config.json` 示例：

```json
{
  "default": "银月",
  "prefix": "主人，",
  "max_chars": 140,
  "voices": {
    "银月": {"mode": "clone", "audio": "/数据目录/bundled/yinyue/reference.wav", "transcript": "/数据目录/bundled/yinyue/transcript.txt"},
    "Serena": {"mode": "preset", "speaker": "serena"}
  }
}
```

将 `prefix` 改成空字符串可关闭称呼，或换成喜欢的开场词。已有称呼不会重复添加。修改 `default` 选择已导入音色；程序下次调用即读取新配置。

```bash
# 指定某份音色，只对本次生效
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
- **缺模型：** 银月及其他导入音色运行 `setup`，Serena 运行 `setup --preset`。推理强制离线，不会偷偷补下载。
- **合成慢/内存紧张：** 缩短 `max_chars`、关闭其他大型模型。安装器的 hook 超时为 300 秒，队列过长可能被客户端终止。
- **旧客户端没有 `last_assistant_message`：** hook 会静默跳过，升级客户端或使用规则模式；不回退读取其他聊天记录。

测试覆盖与实测结果见 [VALIDATION.md](VALIDATION.md)。Claude Code 接入格式与合成分别验证；不把模拟事件测试声称为完整客户端会话测试。

## 上游与许可

代码采用 [MIT](LICENSE)。银月参考音频和逐字稿现已随仓库公开；不包含 ZC 录音。模型与依赖保留各自许可，项目不重新授权它们：

- [Qwen3-TTS 官方](https://github.com/QwenLM/Qwen3-TTS) · [MLX-Audio](https://github.com/Blaizzy/mlx-audio)
- [CustomVoice 8bit 模型](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit) · [Base 8bit 模型](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit)
- [Codex 官方 Hooks 文档](https://learn.chatgpt.com/docs/hooks) · [Claude Code 官方 Hooks 文档](https://code.claude.com/docs/en/hooks)

灵感来自此前使用的 [lucastononro/notify](https://github.com/lucastononro/notify)。这里的实现使用本地 Qwen3-TTS，未复制该项目代码或音频。
