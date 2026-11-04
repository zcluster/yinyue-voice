# 验证记录 · 2026-11-05

硬件：Apple M4、24GB 统一内存，macOS。此记录不是其他芯片、操作系统或客户端版本的性能保证。

## 已通过

- `uv sync --locked`：独立环境安装成功；生成 `yinyue` 命令。Python 3.13.11、mlx-audio 0.5.9、MLX 0.32.4，完整版本见 uv.lock。
- `python -m unittest discover -s tests -v`：6 项测试。覆盖 Markdown/路径清理、保留有意义的数字与输入/输出文字、称呼防重复、Stop 事件筛选、音频失败时空 JSON 返回、Codex/Claude 配置合并、重复安装与卸载、不覆盖损坏 JSON、名称路径穿越拒绝。
- 安装环境中的 CLI hook：空 Stop 和 SubagentStop 输入均返回 `{}`、退出码 0。
- `uv build`：sdist 和 wheel 构建成功；检查 wheel 文件列表，没有录音、模型、配置或私人资料。
- 预设 Serena：用项目源码和已有 Python 3.12 语音环境真实生成有效 24kHz WAV。
- 克隆导入：通过项目 `voice --denoise` 命令转换一段本地授权参考录音，写入临时数据目录；没有放入仓库。
- 克隆推理：使用新安装的 Python 3.13 锁定环境和项目 CLI 真实生成有效 24kHz WAV。离线模式由项目代码设置。
- 两项音频检查：非空、样本值有限且包含有效信号，均超过一秒。

模型测试复用了本机已下载、与代码固定版本相同的权重，没有为测试再次下载约 6GB 模型。所有参考录音、逐字稿和合成 WAV 均在仓库之外；不作为公开测试夹具。

## 未声称已经验证

- 没有在真实 Codex / Claude Code 会话中启用新项目 hook；为避免与作者当前全局播报重复，只在临时配置目录验证安装和卸载，并通过官方事件字段的模拟输入验证协议。
- 不保证所有旧版客户端包含 `last_assistant_message`，也不保证托管环境允许本地 hook 或访问扬声器。安装后需要各自完成 hook 信任和实际会话测试。
- 没有测试其他 Mac 机型、内存容量，也没有支持 Windows/Linux/Intel 的推理。
- 没有做音色相似度、降噪效果的客观质量评分。效果需要用户用自己的授权录音试听确认。
- 下载函数使用 Hugging Face 标准 snapshot_download API；本次测试未从零下载完整模型。

CI 只运行无需 GPU、音频、账户或模型下载的标准库测试。真实音频测试需要在 Apple Silicon 本机执行。
