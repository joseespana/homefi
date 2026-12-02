import AVFoundation
import AVKit
import SwiftUI

/// What the sound goes out through, for the icon and the label (Android `AudioOutputKind`).
enum AudioOutputKind {
    case usb, wired, bluetooth, speaker, airplay, line, other

    init(_ port: AVAudioSession.Port) {
        switch port {
        case .usbAudio: self = .usb
        case .headphones, .headsetMic: self = .wired
        case .bluetoothA2DP, .bluetoothLE, .bluetoothHFP: self = .bluetooth
        case .builtInSpeaker, .builtInReceiver: self = .speaker
        case .airPlay, .HDMI, .carAudio: self = .airplay
        case .lineOut: self = .line
        default: self = .other
        }
    }

    var symbol: String {
        switch self {
        case .usb: "cable.connector"
        case .wired: "headphones"
        case .bluetooth: "headphones.circle"
        case .speaker: "speaker.wave.2"
        case .airplay: "airplayaudio"
        case .line: "cable.connector.horizontal"
        case .other: "hifispeaker"
        }
    }

    var label: String {
        switch self {
        case .usb: String(localized: "USB DAC", table: "Player")
        case .wired: String(localized: "Headphone jack", table: "Player")
        case .bluetooth: String(localized: "Bluetooth", table: "Player")
        case .speaker: String(localized: "Phone speaker", table: "Player")
        case .airplay: String(localized: "AirPlay or HDMI", table: "Player")
        case .line: String(localized: "Line out / dock", table: "Player")
        case .other: String(localized: "Other output", table: "Player")
        }
    }
}

/// Where the audio plays right now, kept up to date as headphones come and go.
@MainActor
@Observable
final class AudioOutputWatcher {
    private(set) var kind: AudioOutputKind = .speaker
    private(set) var name = ""
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        refresh()
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh() {
        let output = AVAudioSession.sharedInstance().currentRoute.outputs.first
        kind = output.map { AudioOutputKind($0.portType) } ?? .speaker
        name = output?.portName ?? ""
    }
}

/// The system's own route button (AirPlay, Bluetooth, speakers): iOS decides which outputs exist.
struct RoutePickerButton: UIViewRepresentable {
    var tint: UIColor = .label

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.activeTintColor = UIColor(Color.homefiAccent)
        view.tintColor = tint
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) { view.tintColor = tint }
}

/// "Audio output": where it plays now and the system's button to change it. Unlike Android, iOS does
/// not let an app list or force outputs: the choice always goes through the system sheet.
struct OutputPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var watcher = AudioOutputWatcher()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: watcher.kind.symbol).font(.title2).foregroundStyle(Color.homefiAccent).frame(width: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(watcher.name.isEmpty ? watcher.kind.label : watcher.name).font(.body.weight(.semibold))
                            Text(watcher.kind.label).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "checkmark").foregroundStyle(Color.homefiAccent)
                            .accessibilityLabel(Text("Selected", tableName: "Player"))
                    }
                }
                Section {
                    HStack {
                        Text("Change output", tableName: "Player")
                        Spacer()
                        RoutePickerButton().frame(width: 44, height: 44)
                    }
                } footer: {
                    Text("iOS picks where the sound goes. Tap the button to choose AirPlay, Bluetooth or the speaker; HomeFi plays through whatever you pick.", tableName: "Player")
                }
            }
            .navigationTitle(Text("Audio output", tableName: "Player"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(String(localized: "Done", table: "Player")) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}
