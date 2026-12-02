import SwiftUI

/// Settings → Player: the layout, the progress bar and the lyrics. Everything saves as you change it.
struct PlayerSettingsView: View {
    @Environment(PlayerSettingsStore.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                Picker(selection: $prefs.layout) {
                    ForEach(PlayerLayout.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                } label: {
                    Text("Player layout", tableName: "Player")
                }
                .pickerStyle(.inline)
                Toggle(isOn: $prefs.layoutEverywhere) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use the layout’s look in the whole app", tableName: "Player")
                        Text(prefs.layoutEverywhere
                             ? "Bars, lists, buttons, settings and the mini player take the layout’s colours, fonts and shapes."
                             : "Only the full-screen player changes; the rest keeps the HomeFi look.", tableName: "Player")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Player layout", tableName: "Player")
            }

            Section {
                Picker(selection: $prefs.progressStyle) {
                    ForEach(ProgressStyle.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Progress bar", tableName: "Player")
                }
                Picker(selection: $prefs.progressThickness) {
                    ForEach(ProgressThickness.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Thickness", tableName: "Player")
                }
                Toggle(isOn: $prefs.progressAnimated) { Text("Animate while playing", tableName: "Player") }
                ProgressTrack(fraction: 0.4, style: prefs.progressStyle, thickness: prefs.progressThickness,
                              animate: prefs.progressAnimated, seed: "preview")
                    .frame(height: 32)
                    .listRowSeparator(.hidden)
            } header: {
                Text("Progress bar", tableName: "Player")
            }

            Section {
                Picker(selection: $prefs.lyricsMode) {
                    ForEach(LyricsMode.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Mode", tableName: "Player")
                }
                Text("Normal shows all the words and follows the song; karaoke shows one big line that fills in as it’s sung", tableName: "Player")
                    .font(.caption).foregroundStyle(.secondary)
                Picker(selection: $prefs.lyricsSize) {
                    ForEach(LyricsSize.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Text size", tableName: "Player")
                }
                Stepper(
                    value: $prefs.lyricsOffsetMs, in: LyricsTiming.range, step: LyricsTiming.stepMs
                ) {
                    Text("Timing: \(LyricsTiming.text(prefs.lyricsOffsetMs)) s", tableName: "Player")
                }
                Text("Move the lyrics later if they run ahead of the music (Bluetooth headphones), earlier if they lag behind", tableName: "Player")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle(isOn: $prefs.lyricsAutoOpen) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open the lyrics automatically", tableName: "Player")
                        Text("When a song has lyrics, the player shows them right away", tableName: "Player")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $prefs.lyricsMascot) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HomeFito sings in karaoke", tableName: "Player")
                        Text("Turn it off on slow phones to save battery", tableName: "Player")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Lyrics", tableName: "Player")
            }
        }
        .navigationTitle(Text("Player", tableName: "Player"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
