# Orca Voice

**日本語** | [English](README.en.md) | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)

[Orca](https://github.com/stablyai/orca) で開いている AI エージェントのチャットと、**声で会話する** Mac アプリです。
話しかけると Orca のチャットに送り、返事を読み上げ、また聞き始めます。日本語・英語・中国語（普通話）に対応しています。

[<img src="docs/demo.ja.png" width="720" alt="デモ動画を再生する。左が Orca のチャット、右が Orca Voice">](https://www.toyscreation.jp/orca-voice/demo.ja.mp4)

▶ 画像を押すと、デモ動画が開きます（38秒・音声あり）。[英語版はこちら](https://www.toyscreation.jp/orca-voice/demo.en.mp4)。
<sub>待ち時間は短くしています。アプリの声は録音に入らなかったため、同じ声と文で入れ直しました。音声: VOICEVOX:春日部つむぎ</sub>

<img src="docs/screenshot.png" width="420" alt="Orca Voice の画面。会話の状態、話した内容と返事、マイクと出力、チャット・言語・声の選択が並んでいる">

> [!NOTE]
> 非公式の試作版です。Orca の開発元（Stably AI）とは関係ありません。

## できること

- **手を使わない会話** — 話し終わりを自動で見つけて送信し、返事を読み終えたらまた聞きます。
- **早い返事** — エージェントが書いている途中から、できた文を順に読み上げます。待つ間は短い相づちを打ちます。
- **割り込み** — 読み上げ中に話しかけると止まります。「うん」「はい」などの相づちでは止まりません。「ストップ」で黙ります。英語では、2〜3語だけの発言は自分の読み上げの聞き違いとみなすので、「wait」か「stop」で始めると確実です。
- **耳で聞きやすい返事** — 記号や URL は読まず、コードや表は「画面に出しておきました」と伝えます。
- **3つの言語** — 会話も画面の表示も、日本語・英語・中国語から選べます。声は言語ごとに覚えます。
- **使っている機器が見える** — いまのマイクと、音の出口（イヤホンかスピーカーか）を表示します。
- **Orca と連動** — チャットを選ぶと、Orca でもそのチャットのあるワークスペースが開きます。
- **エージェントを選ばない** — Orca のチャット画面で動くものなら使える作りです（会話の確認は OpenCode）。

## 必要なもの

| | |
|---|---|
| macOS 26 以降 | Mac 内蔵の音声認識を使います |
| [Orca](https://github.com/stablyai/orca) | 動作確認は 1.4.329 |
| Command Line Tools | ビルドに使います（Xcode は不要） |
| VOICEVOX（日本語でおすすめ） | 自然な声で読み上げます。なければ Mac の声を使います。英語と中国語は Mac の声だけです |

## 入れ方

### 1. Command Line Tools

```sh
xcode-select --install
```

### 2. Orca

Orca を起動し、使いたいエージェントを**チャット画面で**開いておきます。ターミナルで動かしているエージェントは選べません。
次のコマンドで一覧が出れば準備完了です。

```sh
orca agent list
```

`orca` が見つからなくても、Orca が `/Applications` にあればアプリは動きます。別の場所にある場合は、環境変数 `ORCA_CLI` で指定します。

### 3. VOICEVOX（おすすめ）

[公式サイト](https://voicevox.hiroshiba.jp/)から Mac 版のアプリを入れて、起動しておきます。Orca Voice を使う間は、開いたままにしてください。

次のコマンドで版の名前が出れば動いています。

```sh
curl http://127.0.0.1:50021/version
```

### 4. Orca Voice

```sh
git clone https://github.com/morita-toyscreation/orca-voice.git
cd orca-voice
scripts/build-app.sh --install
```

`/Applications` に「Orca Voice」が入ります。初めて会話を始めるときに、マイクの許可を求められます。

## 使い方

1. Orca Voice を開き、**チャット**・**会話の言語**・**声**を選びます。
2. 「会話を始める」を押して、話しかけます。
3. 終わるときは「終了」を押します。

最初のひとことには「話し言葉で短く答えて」という案内が付きます。Orca のチャットにもその文が表示されます。

### 英語・中国語で使う

- 初めて選んだ言語では、会話を始めるときに macOS が聞き取り用のデータを取り込みます。少し時間がかかります。
- もっと自然な声を使うには、システム設定 → アクセシビリティ → 読み上げコンテンツ で、高品質な声を追加します。追加した声は一覧の上に出ます。
- 画面の表示は、最初は Mac の言語に合わせます。一番下の「表示言語」で変えられます。会話の言語とは別に選べます。

## 知っておいてほしいこと

- **許可の確認は声では答えられません。** エージェントがコマンドの実行などの許可を求めたら、声で知らせます。内容を見て、Orca の画面で答えてください。
- **聞き間違いもそのまま送られます。** 無音を見つけると自動で送信するので、取り消せない作業を頼むときは気をつけてください。
- **Orca で開くのはワークスペースまでです。** 1つのワークスペースにチャットが複数あるときは、Orca でタブを選んでください。タブを直接開く公式のコマンドがないためです。
- **音声は Mac の外に出ません。** 認識は Mac の中で行い、読み上げる声も、手元の VOICEVOX か Mac の声で作ります。文字になった発言は、Orca のエージェントが使う AI サービスに送られます。
- アプリを作り直すと、マイクの許可をもう一度求められることがあります。

## うまくいかないとき

| 症状 | 確かめること |
|---|---|
| チャットが出てこない | Orca が起動しているか。チャット画面で開いているか。新しいチャットは、Orca でひとこと送ると一覧に出る。右の更新ボタンを押す |
| VOICEVOX の声が出てこない | VOICEVOX のアプリが開いているか。開いてから、右の更新ボタンを押す |
| 声が聞き取られない | システム設定 → プライバシーとセキュリティ → マイク。アプリを作り直した後は、許可をもう一度求められることがある |
| 「準備できませんでした」と出る | ほかの通話アプリを閉じる。イヤホンをつなぎ直す |
| 自分の声で止まってしまう | 音量を下げるか、イヤホンを使う |

## 開発

```sh
scripts/test.sh        # テスト
scripts/build-app.sh   # build/ にアプリを作る
```

マイクも音も使わずに、音声ファイルで会話を通しで試せます。**本物のチャットに送信される**ので、試験用のチャットを使ってください。

```sh
swift run orca-voice chats
```

```sh
swift run orca-voice simulate 質問.wav 割り込み.wav --chat <チャットのID> --voice voicevox:8
```

英語と中国語は `--language en`、`--language zh` を付けます。言語を足すときは、`Language.swift` と `TurnTaking.swift` に書き足します。

- `Sources/OrcaVoiceCore` — 話し終わりや割り込みの判断、文の切り出し、Orca とのやり取り
- `Sources/orca-voice` — 音声の入出力、会話の進行、画面

VOICEVOX が別の場所で動いている場合は、環境変数 `VOICEVOX_URL` で指定できます。

## ライセンス

[MIT](LICENSE) です。著作権表示と許諾文を残せば、改造も再配布も商用利用も自由です。

### 改変して配るときの書き方

`LICENSE` ファイルを残したまま配ってください。自分の変更分の著作権を書きたいときは、元の行を消さずに、その下へ足します（許諾文は省略せず、全文を残します）。

```text
MIT License

Copyright (c) 2027 orca-voice contributors
Copyright (c) 2027 あなたの名前

Permission is hereby granted, free of charge, ...
```

必須ではありませんが、README に元のプロジェクトを書いておくと親切です。

```markdown
このアプリは [Orca Voice](https://github.com/morita-toyscreation/orca-voice)（MIT License）を改変したものです。
```

アプリだけを配るときも、`LICENSE` の内容を同梱するか、アプリ内や配布ページで読めるようにしてください。

### VOICEVOX の音声

VOICEVOX は同梱していません。**合成した音声を公開・配布するときは**、[VOICEVOX の利用規約](https://voicevox.hiroshiba.jp/term/)とキャラクターごとの規約に従い、「VOICEVOX:春日部つむぎ」のようなクレジットを入れてください。
