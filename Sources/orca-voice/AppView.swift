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
    @AppStorage("language") private var language = Language.japanese

    private var isOn: Bool { conversation.phase != .off }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Circle().fill(color).frame(width: 14, height: 14)
                Text(conversation.phase.rawValue).font(.headline)
                Spacer()
                Button(isOn ? "終了" : "会話を始める") {
                    Task {
                        if isOn { await conversation.stop() } else { await conversation.start(session: chat, language: language, voice: voice) }
                    }
                }
                .keyboardShortcut(.return)
                .buttonStyle(.borderedProminent)
                .disabled(!isOn && (chat.isEmpty || voice.isEmpty))
            }

            VStack(alignment: .leading, spacing: 8) {
                line("あなた", conversation.heard.isEmpty ? conversation.lastSaid : conversation.heard)
                line("返事", SpokenText.clean(conversation.reply, language))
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
                Picker("チャット", selection: Binding(get: { chat }, set: { chat = $0; showInOrca() })) {
                    if chats.isEmpty { Text("Orca でチャットを開いてください").tag("") }
                    ForEach(chats) { Text($0.label).tag($0.id) }
                }
                Button("更新", systemImage: "arrow.clockwise") { Task { await refresh() } }.labelStyle(.iconOnly)
            }
            .disabled(isOn)
            Picker("言語", selection: $language) { ForEach(Language.allCases) { Text($0.name).tag($0) } }.disabled(isOn)
            Picker("声", selection: Binding(get: { voice }, set: { voice = $0; UserDefaults.standard.set($0, forKey: voiceKey) })) {
                ForEach(voices) { Text($0.name).tag($0.id) }
            }
            .disabled(isOn)
        }
        .padding(18)
        .frame(width: 420)
        .task { await refresh() }
        .onChange(of: language) { Task { await refreshVoices() } }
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
                    device("マイク", devices.input, symbol: "mic.slash")
                    device("出力", devices.output, symbol: "speaker.slash")
                }
                Spacer()
                Button("変更…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
                }
                .controlSize(.small)
            }
            if devices.output?.isLoudspeaker == true {
                Text("スピーカーから音が出ます。自分の声で止まるときは、イヤホンを使ってください。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func device(_ role: String, _ device: AudioDevices.Device?, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: device?.symbol ?? symbol).frame(width: 18).accessibilityHidden(true)
            Text("\(role):\(device?.name ?? "見つかりません")").lineLimit(1)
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
                listProblem = "Orca でチャットの場所を開けませんでした: \(error.localizedDescription)"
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
        if !chats.contains(where: { $0.id == chat }) { chat = chats.first?.id ?? "" }
    }
}
