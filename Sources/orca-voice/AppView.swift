import OrcaVoiceCore
import SwiftUI

struct OrcaVoiceApp: App {
    var body: some Scene {
        Window("Orca Voice", id: "main") { AppView() }
            .windowResizability(.contentSize)
            .windowLevel(.floating)
    }
}

struct AppView: View {
    @State private var conversation = Conversation()
    @State private var chats: [OrcaAgent] = []
    @State private var voices: [VoiceOption] = []
    @State private var listProblem: String?
    @State private var devices = AudioDevices()
    @State private var voice = ""
    @AppStorage("chat") private var chat = ""
    @AppStorage("language") private var language = Display.language
    @AppStorage(Display.key) private var display = Display.language

    private var isOn: Bool { conversation.phase != .off }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Circle().fill(color).frame(width: 14, height: 14)
                Text(conversation.phase.name).font(.headline)
                Spacer()
                Button(isOn ? Display.text("終了", "End", "结束") : Display.text("会話を始める", "Start talking", "开始对话")) {
                    Task {
                        if isOn { await conversation.stop() } else { await conversation.start(session: chat, language: language, voice: voice) }
                    }
                }
                .keyboardShortcut(.return)
                .buttonStyle(.borderedProminent)
                .disabled(!isOn && (chat.isEmpty || voice.isEmpty))
            }

            VStack(alignment: .leading, spacing: 8) {
                line(Display.text("あなた", "You", "你"), conversation.heard.isEmpty ? conversation.lastSaid : conversation.heard)
                line(Display.text("返事", "Reply", "回复"), SpokenText.clean(conversation.reply, language))
            }
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)

            if let problem = conversation.problem ?? listProblem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }

            if let notice = conversation.notice {
                Text(notice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            deviceRows
            Divider()
            HStack {
                Picker(Display.text("チャット", "Chat", "聊天"), selection: Binding(get: { chat }, set: { chat = $0; conversation.clear(); showInOrca() })) {
                    if chats.isEmpty {
                        Text(Display.text("Orca でチャットを開いてください", "Open a chat in Orca", "请在 Orca 中打开聊天")).tag("")
                    } else if chat.isEmpty {
                        Text(Display.text("チャットを選んでください", "Choose a chat", "请选择聊天")).tag("")
                    }
                    ForEach(chats) { Text($0.label).tag($0.id) }
                }
                Button(Display.text("更新", "Refresh", "刷新"), systemImage: "arrow.clockwise") { Task { await refresh() } }.labelStyle(.iconOnly)
            }
            .disabled(isOn)
            Picker(Display.text("会話の言語", "Spoken language", "对话语言"), selection: $language) { ForEach(Language.allCases) { Text($0.name).tag($0) } }.disabled(isOn)
            Picker(Display.text("声", "Voice", "声音"), selection: Binding(get: { voice }, set: { voice = $0; UserDefaults.standard.set($0, forKey: voiceKey) })) {
                ForEach(voices) { Text($0.name).tag($0.id) }
            }
            .disabled(isOn)

            Divider()
            Picker(selection: $display) {
                ForEach(Language.allCases) { Text($0.ownName).tag($0) }
            } label: {
                Label(Display.text("表示言語", "Display language", "显示语言"), systemImage: "globe")
            }
            .controlSize(.small)
        }
        .padding(18)
        .frame(width: 420)
        .task { await refresh() }
        .onChange(of: language) { Task { await refreshVoices() } }
        .onChange(of: display) { Task { await refresh() } }
    }

    private var color: Color {
        switch conversation.phase {
        case .off: .gray
        case .starting: .yellow
        case .listening: .green
        case .thinking: .orange
        case .speaking: .blue
        }
    }

    private var deviceRows: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 6) {
                    device(Display.text("マイク", "Microphone", "麦克风"), devices.input, symbol: "mic.slash")
                    device(Display.text("出力", "Output", "输出"), devices.output, symbol: "speaker.slash")
                }
                Spacer()
                Button(Display.text("変更…", "Change…", "更改…")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
                }
                .controlSize(.small)
            }
            if devices.output?.isLoudspeaker == true {
                Text(Display.text(
                    "スピーカーから音が出ます。自分の声で止まるときは、イヤホンを使ってください。",
                    "Sound comes out of a loudspeaker. If the app stops at its own voice, use headphones.",
                    "声音从扬声器输出。如果被自己的声音打断，请使用耳机。"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func device(_ role: String, _ device: AudioDevices.Device?, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: device?.symbol ?? symbol).frame(width: 18).accessibilityHidden(true)
            Text(role + Display.text("：", ": ", "：") + (device?.name ?? Display.text("見つかりません", "Not found", "未找到"))).lineLimit(1)
            if let kind = device?.kind, !kind.isEmpty { Text(kind).foregroundStyle(.secondary).lineLimit(1) }
        }
        .font(.callout)
    }

    private func line(_ who: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(who).font(.caption).foregroundStyle(.secondary)
            Text(text.isEmpty ? "—" : text).lineLimit(5).textSelection(.enabled)
        }
    }

    /// Each language remembers its own voice.
    private var voiceKey: String { language == .japanese ? "voice" : "voice.\(language.rawValue)" }

    private func refreshVoices() async {
        let wanted = language, found = await Voices.options(wanted)
        // The language may have been changed again in the meantime.
        guard wanted == language else { return }
        let saved = UserDefaults.standard.string(forKey: voiceKey)
        voices = found
        voice = found.first { $0.id == saved }?.id ?? Voices.preferred(found)?.id ?? ""
    }

    /// Brings up the chosen chat's workspace, with Orca behind this window.
    private func showInOrca() {
        guard let chosen = chats.first(where: { $0.id == chat }) else { return }
        Task {
            do {
                try await conversation.show(chosen)
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").first?.activate()
                listProblem = nil
            } catch {
                listProblem = Display.text(
                    "Orca でチャットの場所を開けませんでした: ", "Could not open the chat's workspace in Orca: ", "无法在 Orca 中打开该聊天所在的工作区："
                ) + error.localizedDescription
            }
        }
    }

    private func refresh() async {
        await refreshVoices()
        do {
            chats = try await conversation.chats()
            listProblem = nil
        } catch {
            chats = []
            listProblem = error.localizedDescription
        }
        // Never move on to another chat by itself: what is said next would be sent there.
        if !chat.isEmpty, !chats.contains(where: { $0.id == chat }) {
            chat = ""
            conversation.clear()
        }
    }
}
