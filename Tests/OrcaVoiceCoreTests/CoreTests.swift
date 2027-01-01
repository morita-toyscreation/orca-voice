import Foundation
import Testing
@testable import OrcaVoiceCore

private let ja = TurnTaking(.japanese), en = TurnTaking(.english), zh = TurnTaking(.chinese)
private func clean(_ text: String) -> String { SpokenText.clean(text, .japanese) }

@Suite struct SpokenTextTests {
    @Test func stripsMarkdown() {
        #expect(clean("## 結果\n- **成功**は`3件`です") == "結果\n成功は3件です")
        #expect(clean("[手順](https://example.com/a)を見て") == "手順を見て")
        #expect(clean("https://example.com/x を開く") == "リンク を開く")
    }
    @Test func announcesCodeAndTablesInsteadOfReadingThem() {
        #expect(clean("```swift\nlet a = 1\n```") == Language.japanese.codeNotice)
        #expect(clean("| a | b |\n|---|---|\n| 1 | 2 |") == Language.japanese.tableNotice)
    }
    @Test func shortensPaths() {
        #expect(clean("src/app/main.swift を直しました") == "main.swift を直しました")
        #expect(clean("/Users/a/b/c.ts を見ました") == "c.ts を見ました")
        #expect(clean("1/2 の確率") == "1/2 の確率")
    }
}

@Suite struct SentenceChunkerTests {
    @Test func speaksEachSentenceOnce() {
        var c = SentenceChunker(.japanese)
        #expect(c.feed("確認", isComplete: false) == [])
        #expect(c.feed("確認しました。次に", isComplete: false) == ["確認しました。"])
        #expect(c.feed("確認しました。次に直します。", isComplete: false) == ["次に直します。"])
        #expect(c.feed("確認しました。次に直します。以上", isComplete: true) == ["以上"])
        #expect(c.feed("確認しました。次に直します。以上", isComplete: true) == [])
    }
    @Test func startsEarlyAtACommaOnlyOnce() {
        var c = SentenceChunker(.japanese)
        #expect(c.feed("テストは全部通っていて、問題は、", isComplete: false) == ["テストは全部通っていて、"])
    }
    @Test func waitsForTheEndOfACodeBlock() {
        var c = SentenceChunker(.japanese)
        #expect(c.feed("直しました。\n```\nlet a。\n", isComplete: false) == ["直しました。"])
        #expect(c.feed("直しました。\n```\nlet a。\n```\n終わり。", isComplete: false) == [Language.japanese.codeNotice, "終わり。"])
    }
    @Test func announcesAStreamedTableOnce() {
        var c = SentenceChunker(.japanese)
        var all = c.feed("| a。 |\n", isComplete: false)
        all += c.feed("| a。 |\n|---|\n| b |\n", isComplete: false)
        all += c.feed("| a。 |\n|---|\n| b |\n以上です。", isComplete: true)
        #expect(all == [Language.japanese.tableNotice, "以上です。"])
    }
    @Test func keepsDecimalsTogether() {
        var c = SentenceChunker(.japanese)
        #expect(c.feed("版は1.5です。", isComplete: false) == ["版は1.5です。"])
    }
}

@Suite struct TurnTakingTests {
    @Test func waitsLongerForAnUnfinishedThought() {
        let done = ja.silenceNeeded(after: "テストを実行してください")
        let hanging = ja.silenceNeeded(after: "テストなんですけど")
        #expect(done < 1 && hanging >= 2)
        #expect(ja.silenceNeeded(after: "") == .infinity)
    }
    @Test func backchannelsDoNotInterrupt() {
        for word in ["うん", "はい", "うんうん", "なるほど", "そうですね"] {
            #expect(!ja.isInterruption(word, whileSaying: "テストは通りました。"))
        }
    }
    @Test func hesitationsAreNotSent() {
        for word in ["", "あ", "あ。", "えっと、", "うーん", "あの、えっと"] { #expect(ja.isFillerOnly(word)) }
        for word in ["はい", "ええ、お願いします", "3", "青", "あの関数", "うん"] { #expect(!ja.isFillerOnly(word)) }
    }
    @Test func echoDoesNotInterrupt() {
        #expect(!ja.isInterruption("テストは全部通って", whileSaying: "テストは全部通っています。"))
        #expect(!ja.isInterruption("テストは全部とって", whileSaying: "テストは全部通っています。"))
    }
    @Test func realWordsInterrupt() {
        #expect(ja.isInterruption("それより先にこっちを見て", whileSaying: "テストは通りました。"))
        #expect(ja.isInterruption("待って", whileSaying: "テストは通りました。"))
        #expect(ja.isStopOnly("ストップ。") && !ja.isStopOnly("待って、先にこれを直して"))
    }
}

@Suite struct ReplyTrackerTests {
    let user = ConversationEntry(kind: "message", role: "user", text: "質問")
    func says(_ t: String) -> ConversationEntry { .init(kind: "message", role: "assistant", text: t) }

    @Test func ignoresOlderRepliesAndStreams() {
        var t = ReplyTracker(sent: "質問", language: .japanese)
        #expect(t.read([says("前の返事。")], state: "done") == .init())
        #expect(t.read([says("前の返事。"), user], state: "working").speak == [])
        #expect(t.read([user, says("はい。まだ")], state: "working").speak == ["はい。"])
        let end = t.read([user, says("はい。まだです。")], state: "done")
        #expect(end.speak == ["まだです。"] && end.finished)
    }
    @Test func speaksTextBeforeAndAfterATool() {
        var t = ReplyTracker(sent: "質問", language: .japanese)
        let tool = ConversationEntry(kind: "tool")
        #expect(t.read([user, says("見てみます"), tool], state: "working").speak == ["見てみます"])
        #expect(t.read([user, says("見てみます"), tool, says("ありました。")], state: "done").speak == ["ありました。"])
    }
    @Test func reportsAPendingQuestionOnce() {
        var t = ReplyTracker(sent: "質問", language: .japanese)
        let ask = ConversationEntry(kind: "permission", text: "実行しますか", pending: true)
        #expect(t.read([user, ask], state: "working").waitingFor == "実行しますか")
        #expect(t.read([user, ask], state: "working").waitingFor == nil)
    }
    @Test func isNotFinishedBeforeAnyAnswer() {
        var t = ReplyTracker(sent: "質問", language: .japanese)
        #expect(!t.read([user], state: "done").finished)
    }
}

@Suite struct OrcaClientTests {
    @Test func decodesAConversation() throws {
        let json = #"{"ok":true,"result":{"state":"done","entries":[{"kind":"message","role":"assistant","text":"はい"}]}}"#
        let c: Conversation = try OrcaClient.decode(Data(json.utf8))
        #expect(c.entries.first?.text == "はい" && c.state == "done")
    }
    @Test func surfacesOrcasOwnError() {
        let json = #"{"ok":false,"error":{"code":"x","message":"だめでした"}}"#
        #expect(throws: OrcaError.self) { let _: Conversation = try OrcaClient.decode(Data(json.utf8)) }
    }
}

@Suite struct OtherLanguageTests {
    @Test func englishTurns() {
        #expect(en.silenceNeeded(after: "Could you look at the") >= 2 && en.silenceNeeded(after: "I watched the drama") < 2)
        #expect(en.silenceNeeded(after: "Run the tests, please.") < 1 && en.silenceNeeded(after: "Can you fix it?") < 1)
        for word in ["Yeah.", "Okay, right.", "Uh-huh", "I see"] {
            #expect(!en.isInterruption(word, whileSaying: "The tests passed."))
        }
        for word in ["Stop", "Wait.", "Hold on a second", "Look at this first", "Wait, fix this one"] {
            #expect(en.isInterruption(word, whileSaying: "The tests passed."))
        }
        // The app's own "stopwatch", misheard.
        #expect(!en.isInterruption("dont watch I", whileSaying: "Just say the word if you'd like the stopwatch mode."))
        #expect(!en.isInterruption("the tests all passed", whileSaying: "Good news. The tests all passed, and it's fast."))
        #expect(en.isInterruption("is it the same on the other one", whileSaying: "The other tests are the same, and it is on one page."))
        #expect(en.isStopOnly("Stop talking, please.") && !en.isStopOnly("Stop the server") && !en.isInterruption("Stopwatch", whileSaying: "x"))
        #expect(en.isFillerOnly("Um, uh") && !en.isFillerOnly("B") && !en.isFillerOnly("So what now"))
    }
    @Test func chineseTurns() {
        #expect(zh.silenceNeeded(after: "我想改一下，但是") >= 2 && zh.silenceNeeded(after: "帮我看一下") < 1)
        for word in ["嗯嗯", "好的。", "对对对", "明白了"] { #expect(!zh.isInterruption(word, whileSaying: "测试都通过了。")) }
        for word in ["停", "等一下", "先看看这个文件"] { #expect(zh.isInterruption(word, whileSaying: "测试都通过了。")) }
        #expect(!zh.isInterruption("测试都通过", whileSaying: "测试都通过了。"))
        #expect(zh.isStopOnly("停一下吧") && !zh.isStopOnly("停止服务器") && !zh.isStopOnly("停车场在哪里"))
        #expect(zh.isFillerOnly("呃，那个") && !zh.isFillerOnly("嗯"))
    }
    @Test func cutsSentences() {
        var e = SentenceChunker(.english)
        #expect(e.feed("Yes, I checked version 1.5 of the app, and it works. Next, I", isComplete: false)
            == ["Yes, I checked version 1.5 of the app,", "and it works."])
        var c = SentenceChunker(.chinese)
        #expect(c.feed("我已经检查过所有的文件了，没有问题。接下来", isComplete: false) == ["我已经检查过所有的文件了，", "没有问题。"])
        #expect(SpokenText.clean("See https://example.com/x\n```\na\n```", .english) == "See a link\nThe code is on the screen.")
    }
}

@Suite struct WordingTests {
    @Test func keepsTheWholeSentenceWhenOnlyItsBeginningIsFinal() {
        #expect(!Wording.isWhole("How.", before: "How does it work"))
        #expect(Wording.best(final: "How.", before: "How does it work") == "How does it work")
        #expect(Wording.best(final: "", before: "待って") == "待って")
        #expect(Wording.best(final: "you.", before: "Thank you") == "Thank you")
    }
    @Test func prefersTheFinalWording() {
        #expect(Wording.isWhole("How does it work?", before: "How does it work"))
        #expect(Wording.best(final: "How does it work?", before: "How does it work") == "How does it work?")
        #expect(Wording.best(final: "Count to 10.", before: "count to ten") == "Count to 10.")
        #expect(Wording.best(final: ",.., tell me more.", before: "tell me") == "tell me more.")
    }
}
