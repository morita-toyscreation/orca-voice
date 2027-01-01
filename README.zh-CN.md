# Orca Voice

[日本語](README.md) | [English](README.en.md) | **简体中文**

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)

一款 Mac 应用，让你**用语音**与 [Orca](https://github.com/stablyai/orca) 中打开的 AI 智能体聊天。
它会把你说的话发送到 Orca 的聊天，朗读回复，然后继续聆听。支持日语、英语和中文（普通话）。

[<img src="docs/demo.en.png" width="720" alt="播放演示视频。左边是 Orca 的聊天，右边是 Orca Voice">](https://www.toyscreation.jp/orca-voice/demo.en.mp4)

▶ 点击图片打开演示视频（英语，39 秒，有声音）。[日语版](https://www.toyscreation.jp/orca-voice/demo.ja.mp4)。
<sub>等待时间已缩短。日语版录制时没有录到应用的声音，因此用相同的语音和文字重新合成。语音：VOICEVOX:春日部つむぎ</sub>

<img src="docs/screenshot.zh-CN.png" width="420" alt="Orca Voice 的窗口：对话状态、你说的话和回复、麦克风和输出设备，以及聊天、语言和声音的选择">

> [!NOTE]
> 这是非官方的试作版，与 Orca 的开发商 Stably AI 没有关系。本应用不会修改 Orca。

## 功能

- **无需动手的对话** — 自动判断你是否说完并发送，朗读完回复后继续聆听。
- **回复更快** — 智能体还在写的时候，就开始逐句朗读已经写好的部分；等待时会简短回应一声。
- **随时打断** — 朗读时只要你开口，它就会停下。“嗯”“好的”之类的附和不会打断它。说“停一下”可以让它安静。用英语时，只有两三个词的话会被当作误听的朗读声，以“wait”或“stop”开头最可靠。
- **适合听的回复** — 不念符号和网址；遇到代码或表格时，只告诉你已经显示在屏幕上。
- **三种语言** — 对话和界面都可以选择日语、英语或中文，每种语言会记住各自的声音。
- **显示音频设备** — 可以看到正在使用的麦克风，以及声音是从耳机还是扬声器输出。
- **与 Orca 联动** — 选择聊天后，Orca 也会打开该聊天所在的工作区。
- **不限智能体** — 按设计，凡是在 Orca 聊天界面中运行的智能体都可以使用（对话测试使用的是 OpenCode）。

## 系统要求

| | |
|---|---|
| macOS 26 或更高版本 | 使用 macOS 自带的语音识别 |
| [Orca](https://github.com/stablyai/orca) | 已在 1.4.329 上测试 |
| Command Line Tools | 用于构建应用（不需要 Xcode） |
| VOICEVOX（可选） | 声音自然，但仅支持日语。英语和中文使用 macOS 自带的声音 |

## 安装

### 1. Command Line Tools

```sh
xcode-select --install
```

### 2. Orca

启动 Orca，并**在聊天界面中**打开想要对话的智能体。在终端中运行的智能体无法选择。
如果下面的命令能显示列表，就说明准备好了：

```sh
orca agent list
```

即使找不到 `orca` 命令，只要 Orca 位于 `/Applications`，应用就能正常工作。如果安装在其他位置，请用环境变量 `ORCA_CLI` 指定 `orca` 命令的路径。

### 3. VOICEVOX（仅日语需要）

如果只使用中文或英语，可以跳过这一步。

从[官方网站](https://voicevox.hiroshiba.jp/)（日语）安装 Mac 版应用并打开。使用 Orca Voice 期间请保持它处于打开状态。
如果下面的命令能显示版本号，就说明它正在运行：

```sh
curl http://127.0.0.1:50021/version
```

### 4. Orca Voice

```sh
git clone https://github.com/morita-toyscreation/orca-voice.git
cd orca-voice
scripts/build-app.sh --install
```

“Orca Voice”会安装到 `/Applications`。第一次开始对话时，macOS 会请求麦克风权限。

## 使用方法

1. 打开 Orca Voice，选择**聊天**、**对话语言**和**声音**。
2. 点击**开始对话**，然后开始说话。
3. 结束时点击**结束**。

界面语言最初与 Mac 一致，可以用底部的**显示语言**更改，与对话语言分开设置。

你的第一句话会附带一段说明，请智能体用简短的口语回答。这段说明也会显示在 Orca 的聊天中。

第一次使用某种语言时，macOS 会在对话开始时下载语音识别数据，需要稍等片刻。

如果想要更自然的声音，可以在 Mac 系统设置的“辅助功能”中，找到朗读内容的相关设置，添加高质量的声音。添加后会显示在列表顶部。

## 注意事项

- **无法用语音批准请求。** 智能体请求许可（例如运行命令）时，应用会用语音提醒你。请查看内容，并在 Orca 中回答。
- **听错的内容也会照样发送。** 停顿之后会自动发送，所以在要求执行无法撤销的操作时请特别小心。
- **Orca 只会打开到工作区。** 如果一个工作区里有多个聊天，请在 Orca 中自行选择标签页，因为 Orca 没有提供直接打开聊天标签页的公开命令。
- **音频不会离开你的 Mac。** 语音识别和朗读都在 Mac 上完成。识别出的文字会发送到 Orca 中的智能体所使用的 AI 服务。
- 重新构建应用后，macOS 可能会再次请求麦克风权限。

## 疑难解答

| 问题 | 检查事项 |
|---|---|
| 找不到聊天 | Orca 是否正在运行，智能体是否在聊天界面中打开。新聊天需要先在 Orca 里发送一条消息才会出现在列表中。然后点击右侧的刷新按钮 |
| 找不到 VOICEVOX 的声音 | 语言是否选择了日语，VOICEVOX 应用是否已打开。打开后点击刷新按钮 |
| 听不到你说话 | 系统设置 → 隐私与安全性 → 麦克风。重新构建应用后，可能需要再次授权 |
| 显示“无法准备好麦克风和输出设备” | 关闭其他通话应用，或重新连接耳机 |
| 被自己的声音打断 | 调低音量，或使用耳机 |

## 开发

```sh
scripts/test.sh        # 运行测试
scripts/build-app.sh   # 将应用构建到 build/
```

可以用音频文件完整地测试一次对话，不需要麦克风，也不会发出声音。由于**消息会发送到真实的聊天**，请使用专门用于测试的聊天。

```sh
swift run orca-voice chats
```

```sh
swift run orca-voice simulate 提问.wav 打断.wav --chat <聊天 ID> --language zh
```

`--language` 可以是 `ja`、`en` 或 `zh`。如需添加语言，请修改 `Language.swift` 和 `TurnTaking.swift`。

- `Sources/OrcaVoiceCore` — 判断说话结束和打断、切分句子、与 Orca 通信
- `Sources/orca-voice` — 音频输入输出、对话流程、界面

如果 VOICEVOX 运行在其他地址，可以用环境变量 `VOICEVOX_URL` 指定。

## 许可证

采用 [MIT](LICENSE) 许可证。只要保留版权声明和许可声明，就可以自由修改、再分发和商用。

### 分发修改版时的写法

请保留 `LICENSE` 文件。如果想为自己的修改部分声明版权，请不要删除原来的那一行，而是在它下面另加一行（许可声明在这里有省略，实际请保留全文）。

```text
MIT License

Copyright (c) 2027 orca-voice contributors
Copyright (c) 2027 你的名字

Permission is hereby granted, free of charge, ...
```

虽然不是必须的，但建议在 README 中注明原项目：

```markdown
本应用修改自 [Orca Voice](https://github.com/morita-toyscreation/orca-voice)（MIT License）。
```

如果只分发构建好的应用，也请附上 `LICENSE` 的内容，或在应用内、下载页面中展示。

### 使用 VOICEVOX 合成的音频

本项目不包含 VOICEVOX。**如果要公开或分发用它合成的音频**，请遵守 [VOICEVOX 使用条款](https://voicevox.hiroshiba.jp/term/)和各角色的条款（均为日语），并注明来源，例如“VOICEVOX:春日部つむぎ”。
