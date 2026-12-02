import SwiftUI

/// Quality, tags and naming of what gets downloaded (Android's download settings).
struct DownloadSettingsView: View {
    @Environment(DownloadSettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Picker(selection: $store.quality) {
                    ForEach(AudioQuality.ordered, id: \.self) { Text($0.label).tag($0) }
                } label: {
                    Text("Audio quality", tableName: "Downloads")
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Audio quality", tableName: "Downloads")
            } footer: {
                Text("Max downloads Hi-Res (24-bit, studio quality) when Tidal has it. On some phones it is saved in an .m4a file; the sound is just as good.", tableName: "Downloads")
            }
            Section {
                Toggle(isOn: $store.embedCover) { Text("Embed cover art", tableName: "Downloads") }
                Toggle(isOn: $store.embedLyrics) { Text("Embed lyrics", tableName: "Downloads") }
                Toggle(isOn: $store.includeVideos) { Text("Include music videos", tableName: "Downloads") }
                Toggle(isOn: $store.skipExisting) { Text("Skip files that already exist", tableName: "Downloads") }
                VStack(alignment: .leading) {
                    Text("Simultaneous downloads: \(store.threads)", tableName: "Downloads")
                    Slider(value: Binding(get: { Double(store.threads) }, set: { store.threads = Int($0.rounded()) }),
                           in: Double(DownloadSettingsStore.threadRange.lowerBound)...Double(DownloadSettingsStore.threadRange.upperBound),
                           step: 1)
                }
                VStack(alignment: .leading) {
                    Text("File name template", tableName: "Downloads")
                    TextField("{album.artist}/{album.title}/{item.number:02d}. {item.title}", text: $store.template)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote)
                }
            } header: {
                Text("Downloads", tableName: "Downloads")
            }
            Section {
                LabeledContent {
                    Text("Files › HomeFi › Downloads").foregroundStyle(.secondary)
                } label: {
                    Text("Download folder", tableName: "Downloads")
                }
            } footer: {
                Text("Downloads keep going only for a short while when HomeFi is in the background. Keep the app open until they finish.", tableName: "Downloads")
            }
        }
        .navigationTitle(Text("Downloads", tableName: "Downloads"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
