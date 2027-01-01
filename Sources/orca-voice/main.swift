import Foundation
import OrcaVoiceCore

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}

let language = option("--language").map { Language(rawValue: $0) } ?? .japanese
guard let language else {
    print("error: --language is one of \(Language.allCases.map(\.rawValue).joined(separator: ", "))")
    exit(2)
}

switch arguments.first {
case "chats":
    do { for chat in try await OrcaClient().chats() { print(chat.id, chat.state, chat.label, separator: "\t") } }
    catch { print("error: \(error.localizedDescription)"); exit(1) }
case "voices":
    for voice in await Voices.options(language) { print(voice.id, voice.name, separator: "\t") }
case "simulate":
    guard let session = option("--chat") else { print("error: --chat <id> is required"); exit(2) }
    let files = arguments.dropFirst().prefix { !$0.hasPrefix("--") }
    exit(await Simulation.run(files: Array(files), session: session, language: language, voice: option("--voice") ?? "system:"))
case "--help", "-h", "help":
    print("""
    orca-voice                                   open the app
    orca-voice chats                             list the chats open in Orca
    orca-voice voices [--language ja|en|zh]      list the voices
    orca-voice simulate <wav>... --chat <id> [--language ja|en|zh] [--voice <id>]
                                                 talk to a chat from audio files, without microphone or sound
    """)
default:
    OrcaVoiceApp.main()
}
