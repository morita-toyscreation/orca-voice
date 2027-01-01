import CoreAudio
import Foundation
import Observation
import OrcaVoiceCore

/// The microphone and the output that macOS uses right now. Follows changes while the app runs.
@MainActor @Observable
final class AudioDevices {
    struct Device: Equatable {
        enum Link { case builtIn, bluetooth, usb, display, virtual, other }

        var name: String
        var link: Link
        var isInput: Bool
        /// Nil for a microphone, and for an output that does not say.
        var isHeadphones: Bool?

        /// The microphone can hear it, so the app may hear itself.
        var isLoudspeaker: Bool { isHeadphones == false }
        var symbol: String { isInput ? "mic" : isHeadphones == true ? "headphones" : "speaker.wave.2" }

        var kind: String {
            let way = switch link {
            case .builtIn: Display.text("内蔵", "Built-in", "内置")
            case .bluetooth: Display.text("Bluetooth", "Bluetooth", "蓝牙")
            case .usb: "USB"
            case .display: Display.text("ディスプレイ", "Display", "显示器")
            case .virtual: Display.text("仮想", "Virtual", "虚拟")
            case .other: ""
            }
            let shape = switch isHeadphones {
            case true?: Display.text("イヤホン", "Headphones", "耳机")
            case false?: Display.text("スピーカー", "Speaker", "扬声器")
            case nil: ""
            }
            return [way, shape].filter { !$0.isEmpty }.joined(separator: Display.text("・", ", ", "・"))
        }
    }

    private(set) var input: Device?
    private(set) var output: Device?

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let inputSelector = kAudioHardwarePropertyDefaultInputDevice
    private static let outputSelector = kAudioHardwarePropertyDefaultOutputDevice

    init() {
        refresh()
        // Lives as long as the app, so the listeners are never removed.
        for selector in [Self.inputSelector, Self.outputSelector] {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(Self.system, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    private func refresh() {
        input = Self.number(Self.system, Self.inputSelector).flatMap { Self.describe($0, isInput: true) }
        output = Self.number(Self.system, Self.outputSelector).flatMap { Self.describe($0, isInput: false) }
    }

    private static func describe(_ id: AudioObjectID, isInput: Bool) -> Device? {
        guard id != kAudioObjectUnknown, let name = name(of: id) else { return nil }
        let link: Device.Link = switch number(id, kAudioDevicePropertyTransportType) {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeUSB: .usb
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: .display
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate: .virtual
        default: .other
        }
        return Device(name: name, link: link, isInput: isInput, isHeadphones: isInput ? nil : isHeadphones(id))
    }

    /// Nil when the device does not say.
    private static func isHeadphones(_ id: AudioObjectID) -> Bool? {
        // 'hdpn' and 'ispk' come from the built-in jack and speakers.
        switch number(id, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput) {
        case 0x6864_706E: return true
        case 0x6973_706B: return false
        default: break
        }
        // Either a CoreAudio constant or a raw USB terminal type.
        switch streams(id).first.flatMap({ number($0, kAudioStreamPropertyTerminalType) }) {
        case kAudioStreamTerminalTypeHeadphones, 0x0302, 0x0402: return true
        case kAudioStreamTerminalTypeSpeaker, 0x0301, 0x0304: return false
        default: return nil
        }
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(
        _ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = address(selector, scope), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func streams(_ id: AudioObjectID) -> [AudioObjectID] {
        var address = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var found = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &found) == noErr ? found : []
    }

    private static func name(of id: AudioObjectID) -> String? {
        var address = address(kAudioObjectPropertyName), value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
