import SwiftUI

struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(TidalStore.self) private var tidal
    @Environment(ExerciseSettingsStore.self) private var exerciseSettings
    @Environment(DownloadSettingsStore.self) private var downloadSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section {
                    Toggle("Vibrate on buttons", isOn: $settings.haptics)
                } header: {
                    Text("Touch")
                } footer: {
                    Text("A short buzz on play, skip, seek, options, downloads and long presses.")
                }

                Section {
                    NavigationLink { PlayerSettingsView() } label: { Label("Player", systemImage: "play.square") }
                    NavigationLink { ExerciseSettingsView() } label: {
                        Label { VStack(alignment: .leading) {
                            Text("Train")
                            Text(exerciseSettingsSummary(exerciseSettings.settings)).font(.footnote).foregroundStyle(.secondary)
                        } } icon: { Image(systemName: "figure.indoor.cycle") }
                    }
                    NavigationLink { DownloadSettingsView() } label: {
                        Label { LabeledContent(String(localized: "Downloads", table: "Downloads"), value: downloadSettings.summary) }
                            icon: { Image(systemName: "arrow.down.circle") }
                    }
                    NavigationLink { TidalSettingsView() } label: {
                        Label(String(localized: "Tidal lists", table: "Browse"), systemImage: "list.bullet.rectangle")
                    }
                    NavigationLink { AiSettingsView() } label: {
                        Label(String(localized: "settings_ai", table: "AI"), systemImage: "sparkles")
                    }
                }

                Section {
                    Toggle("Resume where you left off", isOn: $settings.resumePlayback)
                } header: {
                    Text("When you open HomeFi")
                } footer: {
                    Text("Brings back the queue and the song that were playing when you closed HomeFi, paused at the same second. Press play to go on.")
                }

                Section {
                    Picker("Style", selection: $settings.mascotMood) {
                        Text("Auto (from the genre)").tag(Mood?.none)
                        ForEach(Mood.allCases) { Text($0.label).tag(Mood?.some($0)) }
                    }
                    Picker("Dance", selection: $settings.mascotDance) {
                        Text("Auto").tag(DanceId?.none)
                        ForEach(DanceId.allCases) { Text($0.label).tag(DanceId?.some($0)) }
                    }
                    if settings.mascotDance == nil {
                        Picker("Famous dances", selection: $settings.mascotSpecials) {
                            ForEach(Specials.allCases) { Text($0.label).tag($0) }
                        }
                    }
                    Picker("Turn sideways", selection: $settings.mascotTurns) {
                        ForEach(Turns.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Arms and legs", selection: $settings.mascotLimbs) {
                        ForEach(MascotLimbs.allCases) { Text($0.label).tag($0) }
                    }
                    if settings.mascotOffset != .zero || settings.mascotScale != 1 {
                        Button("Put the mascot back") {
                            settings.mascotOffset = .zero
                            settings.mascotScale = 1
                        }
                    }
                } header: {
                    Text("Mascot")
                } footer: {
                    if let d = settings.mascotDance { Text(d.hint) }
                }

                Section("Tidal") {
                    if let account = tidal.account {
                        LabeledContent("Account", value: account.countryCode.isEmpty ? account.userId : "\(account.userId) · \(account.countryCode)")
                        Button("Sign out", role: .destructive) { Task { await tidal.logout() } }
                    } else {
                        Text("Not signed in").foregroundStyle(.secondary)
                    }
                }

                Section {
                    Picker("Keep them for", selection: $settings.streamCacheDays) {
                        ForEach(SettingsStore.streamCacheSteps, id: \.self) { days in
                            Text(days == 0 ? String(localized: "Until full") : String(localized: "\(days) d")).tag(days)
                        }
                    }
                    LabeledContent("Saved now", value: streamBytes.map { $0 == 0 ? String(localized: "Nothing saved") : ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? String(localized: "Checking…"))
                    Button {
                        Task { await clearStreams() }
                    } label: {
                        HStack {
                            if clearingStreams { ProgressView() }
                            Text("Clear cache")
                        }
                    }
                    .disabled(clearingStreams || streamBytes == 0)
                } header: {
                    Text("Songs played from Tidal")
                } footer: {
                    Text("A song you play without downloading is saved for a while, so playing it again starts at once without using the internet. It's deleted by itself this long after you last played it. Your downloads and library are never touched.")
                }

                Section("About") {
                    LabeledContent("HomeFi", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    LabeledContent("Core", value: coreVersion())
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { await measureStreams() }
            .onChange(of: settings.streamCacheDays) {
                let days = UInt32(max(0, settings.streamCacheDays))
                Task {
                    await Task.detached { _ = trimStreamCache(cacheDir: Folders.streamCache.path, maxBytes: 2 << 30, keep: [], maxAgeDays: days) }.value
                    await measureStreams()
                }
            }
        }
    }

    @State private var streamBytes: Int64?
    @State private var clearingStreams = false

    private func measureStreams() async {
        let bytes = await Task.detached { streamCacheUsage(cacheDir: Folders.streamCache.path) }.value
        streamBytes = Int64(bytes)
    }

    /// Deletes the played songs; the one playing is kept by the player's file handle anyway.
    private func clearStreams() async {
        guard !clearingStreams else { return }
        clearingStreams = true
        _ = await Task.detached { clearStreamCache(cacheDir: Folders.streamCache.path, keep: []) }.value
        await measureStreams()
        clearingStreams = false
    }
}
