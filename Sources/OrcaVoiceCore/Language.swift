import Foundation

/// A language to talk in. Everything that differs between languages lives here and in `TurnTaking`.
public enum Language: String, CaseIterable, Identifiable, Sendable {
    case japanese = "ja", english = "en", chinese = "zh"

    public var id: String { rawValue }

    /// In the language of the window.
    public var name: String {
        switch self {
        case .japanese: Display.text("日本語", "Japanese", "日语")
        case .english: Display.text("英語", "English", "英语")
        case .chinese: Display.text("中国語（普通話）", "Chinese (Mandarin)", "中文（普通话）")
        }
    }

    /// In the language itself.
    public var ownName: String {
        switch self {
        case .japanese: "日本語"
        case .english: "English"
        case .chinese: "简体中文"
        }
    }

    /// For the recognizer and the voices built into macOS.
    public var localeID: String {
        switch self {
        case .japanese: "ja-JP"
        case .english: "en-US"
        case .chinese: "zh-CN"
        }
    }

    /// Written with spaces between the words.
    var hasSpaces: Bool { self == .english }

    /// Sent once per chat. It is part of the message, so it also shows up in Orca.
    public var introduction: String {
        switch self {
        case .japanese: """
            （ここからは音声での会話です。返事はそのまま声で読み上げられます。友達に話すような自然な日本語の話し言葉で、要点から短く、\
            ふだんは2〜3文で答えてください。箇条書き・表・見出し・絵文字は使わず、コードや長い内容は声で説明せず要点だけ伝えてください。\
            時間のかかる作業は、始める前にひとこと言ってください。聞き取りの間違いがありそうなら、文脈から補ってください。）


            """
        case .english: """
            (This is a voice conversation from here on, and your replies are read aloud as they are. Answer in natural spoken English, \
            the main point first, usually in two or three sentences. Do not use lists, tables, headings or emoji. For code or anything long, \
            say only the key points. Before you start something that takes time, say so briefly. If a word looks misheard, work it out from the context.)


            """
        case .chinese: """
            （从现在开始是语音对话，你的回答会被直接朗读出来。请用自然的普通话口语回答，先说重点，一般两三句话就好。\
            不要使用列表、表格、标题或表情符号；代码和较长的内容只说要点。开始比较花时间的工作之前，请先说一声。\
            如果有像是听错的词，请根据上下文理解。）


            """
        }
    }

    /// Said while the agent has not answered yet.
    public var acknowledgements: [String] {
        switch self {
        case .japanese: ["はい。", "はい、見てみますね。", "そうですね、ちょっと待ってください。"]
        case .english: ["Okay.", "Sure, let me take a look.", "Let me see, one moment."]
        case .chinese: ["好的。", "好，我看一下。", "嗯，请稍等。"]
        }
    }

    public var stillWorking: [String] {
        switch self {
        case .japanese: ["まだやっています。もう少し待ってくださいね。", "まだ続いています。終わったら声をかけますね。"]
        case .english: ["I'm still on it. Just a little longer.", "Still working. I'll tell you when it's done."]
        case .chinese: ["还在处理，请再等一下。", "还没结束，完成后我会告诉你。"]
        }
    }

    public var codeNotice: String {
        switch self {
        case .japanese: "コードは画面に出しておきました。"
        case .english: "The code is on the screen."
        case .chinese: "代码已经显示在屏幕上。"
        }
    }

    public var tableNotice: String {
        switch self {
        case .japanese: "表は画面に出しておきました。"
        case .english: "The table is on the screen."
        case .chinese: "表格已经显示在屏幕上。"
        }
    }

    var link: String {
        switch self {
        case .japanese: "リンク"
        case .english: "a link"
        case .chinese: "链接"
        }
    }

    var stoppedWithError: String {
        switch self {
        case .japanese: "エラーが出て止まりました。詳しくは画面を見てください。"
        case .english: "It stopped with an error. Please check the screen for details."
        case .chinese: "出现错误，已经停止。详细内容请看屏幕。"
        }
    }

    public var couldNotSend: String {
        switch self {
        case .japanese: "すみません、Orca に送れませんでした。"
        case .english: "Sorry, I couldn't send that to Orca."
        case .chinese: "抱歉，没能发送到 Orca。"
        }
    }

    public func waiting(for question: String) -> String {
        switch self {
        case .japanese: "確認が来ています。\(question)。Orca の画面で答えてください。"
        case .english: "It needs your answer. \(question). Please reply in Orca."
        case .chinese: "需要你确认。\(question)。请在 Orca 里回答。"
        }
    }
}
