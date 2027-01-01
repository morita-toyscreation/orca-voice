# Orca Voice

[日本語](README.md) | **English** | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)

A Mac app for **talking out loud** with the AI agent chats you have open in [Orca](https://github.com/stablyai/orca).
It sends what you say to an Orca chat, reads the reply aloud, and goes back to listening. It works in Japanese, English and Mandarin Chinese.

[<img src="docs/demo.en.png" width="720" alt="Play the demo video. Orca's chat is on the left, Orca Voice on the right">](https://www.toyscreation.jp/orca-voice/demo.en.mp4)

▶ Click the picture to open the demo video (39 seconds, with sound). [Japanese version](https://www.toyscreation.jp/orca-voice/demo.ja.mp4).
<sub>Waiting times are shortened. In the Japanese version the app was not captured by the recording, so its lines were made again with the same voice and text. Voice: VOICEVOX:春日部つむぎ</sub>

<img src="docs/screenshot.en.png" width="420" alt="The Orca Voice window: conversation status, what was said and the reply, microphone and output, and the chat, language and voice menus">

> [!NOTE]
> This is an unofficial prototype, not affiliated with Stably AI, the makers of Orca. Orca itself is not modified.

## What it does

- **Hands-free conversation** — It notices when you have finished talking, sends the message, and listens again after reading the reply.
- **Quick replies** — It starts reading finished sentences while the agent is still writing, and says something short while you wait.
- **Interruptions** — Start talking and it stops reading. Listening noises such as "yeah" or "okay" do not stop it, and neither do two or three words, which are often the app's own voice misheard: start with "wait" or "stop" to be sure. Say just "stop" to silence it.
- **Replies made for listening** — It skips symbols and URLs, and tells you that code or a table is on the screen instead of reading it out.
- **Three languages** — Both the conversation and the window can be in Japanese, English or Chinese. Each language remembers its own voice.
- **Shows your audio devices** — See which microphone is in use, and whether sound comes out of headphones or a loudspeaker.
- **Linked with Orca** — Choosing a chat also opens that chat's workspace in Orca.
- **Any agent** — It is built to work with any agent that runs in Orca's chat view. Conversations have been tested with OpenCode.

## Requirements

| | |
|---|---|
| macOS 26 or later | Uses the speech recognition built into macOS |
| [Orca](https://github.com/stablyai/orca) | Tested with 1.4.329 |
| Command Line Tools | Needed to build the app (Xcode is not required) |
| VOICEVOX (optional) | Natural-sounding voices, for Japanese only. English and Chinese use the voices built into macOS |

## Installation

### 1. Command Line Tools

```sh
xcode-select --install
```

### 2. Orca

Start Orca and open the agent you want to talk to **in the chat view**. Agents running in a terminal cannot be selected.
You are ready if this command prints a list:

```sh
orca agent list
```

Even if the `orca` command is not found, the app works as long as Orca is in `/Applications`. If it is somewhere else, set the `ORCA_CLI` environment variable to the path of the `orca` command.

### 3. VOICEVOX (only for Japanese)

Skip this step if you will only use English or Chinese.

Install the Mac app from the [official site](https://voicevox.hiroshiba.jp/) (in Japanese) and open it. Keep it open while you use Orca Voice.
It is running if this command prints a version:

```sh
curl http://127.0.0.1:50021/version
```

### 4. Orca Voice

```sh
git clone https://github.com/morita-toyscreation/orca-voice.git
cd orca-voice
scripts/build-app.sh --install
```

This puts "Orca Voice" in `/Applications`. macOS asks for microphone access the first time you start a conversation.

## Usage

1. Open Orca Voice and choose a **Chat**, a **Spoken language** and a **Voice**.
2. Press **Start talking** and speak.
3. Press **End** when you are done.

The window follows your Mac's language at first. You can change it with **Display language** at the bottom, separately from the language you speak.

Your first message carries a short instruction asking the agent to answer briefly in spoken language. You will see it in the Orca chat too.

The first time you use a language, macOS downloads its speech recognition data when the conversation starts. This takes a little while.

For more natural voices, add a high-quality one in the Mac's System Settings, under Accessibility, in the spoken content section. Voices you add appear at the top of the list.

## Good to know

- **You cannot approve requests by voice.** When the agent asks for permission, for example to run a command, the app tells you. Read the request and answer it in Orca.
- **Misheard words are sent as they are.** Messages go out automatically when you pause, so be careful when asking for anything that cannot be undone.
- **Orca opens the workspace, not the exact chat.** If a workspace has several chats, pick the tab in Orca yourself. Orca has no public command for opening a chat tab.
- **Audio never leaves your Mac.** Recognition and speech both run on the Mac. The recognized text goes to whichever AI service your agent in Orca uses.
- After you rebuild the app, macOS may ask for microphone access again.

## Troubleshooting

| Problem | What to check |
|---|---|
| A chat is missing | Is Orca running, and is the agent open in the chat view? A new chat appears in the list after you send it a first message in Orca. Press the refresh button on the right |
| The VOICEVOX voices are missing | Is the language set to Japanese and the VOICEVOX app open? Open it, then press the refresh button |
| It does not hear you | System Settings → Privacy & Security → Microphone. You may need to allow access again after rebuilding the app |
| It says "Could not get the microphone and the output ready" | Close other calling apps, or reconnect your headphones |
| It stops at the sound of its own voice | Turn the volume down or use headphones |

## Development

```sh
scripts/test.sh        # run the tests
scripts/build-app.sh   # build the app into build/
```

You can run a whole conversation from audio files, without a microphone or sound. It **sends messages to a real chat**, so use one made for testing.

```sh
swift run orca-voice chats
```

```sh
swift run orca-voice simulate question.wav interruption.wav --chat <chat ID> --language en
```

`--language` takes `ja`, `en` or `zh`. To add a language, extend `Language.swift` and `TurnTaking.swift`.

- `Sources/OrcaVoiceCore` — turn taking and interruptions, splitting replies into sentences, talking to Orca
- `Sources/orca-voice` — audio input and output, the flow of the conversation, the window

If VOICEVOX runs at another address, set the `VOICEVOX_URL` environment variable.

## License

[MIT](LICENSE). You may modify, redistribute and use it commercially, as long as you keep the copyright and permission notice.

### If you distribute a modified version

Keep the `LICENSE` file. To claim copyright on your own changes, add a line below the original one without removing it, and keep the full permission text, which is shortened here.

```text
MIT License

Copyright (c) 2027 orca-voice contributors
Copyright (c) 2027 Your Name

Permission is hereby granted, free of charge, ...
```

It is not required, but mentioning the original project in your README is appreciated:

```markdown
This app is a modified version of [Orca Voice](https://github.com/morita-toyscreation/orca-voice) (MIT License).
```

If you distribute only the built app, include the text of `LICENSE` with it, or show it in the app or on the download page.

### Audio made with VOICEVOX

VOICEVOX is not included. **If you publish or distribute audio made with it**, follow the [VOICEVOX terms of use](https://voicevox.hiroshiba.jp/term/) and the terms of each character (both in Japanese), and add a credit such as "VOICEVOX:春日部つむぎ".
