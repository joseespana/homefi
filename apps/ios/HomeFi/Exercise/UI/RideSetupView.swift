import SwiftUI

private let minMinutes = 10
private let maxMinutes = 90
private let minutesStep = 5
private let stepButtonSize: CGFloat = 56
private let bigMinutesSize: CGFloat = 56
private let quickMinutes = [20, 30, 45, 60]
private let maxSentence = 200

// MARK: - Layout and chips

/// Wraps its children onto lines, like a row of chips.
struct RideFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return arrange(width: width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: min(size.width, width), height: size.height))
            x += size.width + spacing
            usedWidth = max(usedWidth, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return (CGSize(width: min(usedWidth, width), height: y + lineHeight), frames)
    }
}

/// A chip that is on or off (genres, popularity, eras, quick lengths).
struct RideChip: View {
    let label: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                Text(label).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(selected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Setup

/// Step 1: how long, what kind of ride, which music. Everything else is in Settings → Train.
struct RideSetupView: View {
    @Environment(RideSession.self) private var ride
    @Environment(\.rideHasAi) private var rideHasAi
    @State private var aiReady = false
    @State private var editingRider = false

    var body: some View {
        let form = ride.form
        let settings = ride.settings.settings
        VStack(spacing: 16) {
            RideSection(title: ex("ex_duration")) {
                lengthControls(form)
            }

            RideSection(title: ex("ex_set_group_rider")) {
                RiderChipButton(rider: settings.rider, miles: settings.bike.usesMiles) { editingRider = true }
            }

            RideSection(title: ex("ex_style")) {
                ForEach(exercisePresets(language: Language.tag), id: \.id) { preset in
                    StyleCard(
                        preset: preset, minutes: form.minutes, settings: settings,
                        selected: form.style == preset.id && form.workout == nil,
                    ) {
                        ride.updateForm { $0.style = preset.id; $0.workout = nil }
                    }
                }
                if let workout = form.workout {
                    Text(ex("ex_workout_by_ai", workout.name)).font(.footnote).foregroundStyle(.secondary)
                }
            }

            RideSection(title: ex("ex_music"), trailing: ex("ex_music_hint")) {
                RideFlowLayout {
                    ForEach(RideGenre.allCases, id: \.self) { genre in
                        RideChip(label: genre.label, selected: form.genres.contains(genre.token)) {
                            ride.updateForm { $0.genres = toggleGenre($0.genres, genre.token) }
                        }
                    }
                    RideChip(label: ex("ex_genre_mix"), selected: form.mix) { ride.updateForm { $0.mix.toggle() } }
                }
                TasteBlock(taste: settings.taste, suggestions: ride.suggestions) { change in ride.updateTaste(change) }
                TextField(ex("ex_sentence"), text: sentenceBinding, prompt: Text(ex("ex_sentence_hint")), axis: .vertical)
                    .lineLimit(1...4)
                    .textInputAutocapitalization(.sentences)
                    .padding(12)
                    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 4)
            }

            RideSection(title: ex("ex_ai")) {
                Toggle(ex("ex_ai_use"), isOn: Binding(
                    get: { form.useAi && aiReady },
                    set: { value in ride.updateForm { $0.useAi = value } },
                ))
                .disabled(!aiReady)
                if !aiReady {
                    Text(exerciseNeedsAiMessage(language: Language.tag)).font(.footnote).foregroundStyle(.secondary)
                } else if form.useAi {
                    RideChatBox(chat: ride.chat)
                }
            }
        }
        .padding(.horizontal, 16)
        .onAppear { aiReady = rideHasAi() }
        .sheet(isPresented: $editingRider) { RiderSheet() }
        .task(id: form.genres) { ride.loadSuggestions(form.genres) }
    }

    private var sentenceBinding: Binding<String> {
        Binding(
            get: { ride.form.sentence },
            set: { value in ride.updateForm { $0.sentence = String(value.prefix(maxSentence)) } },
        )
    }

    @ViewBuilder
    private func lengthControls(_ form: RideSession.Form) -> some View {
        HStack {
            Button {
                Haptics.selection()
                ride.updateForm { $0.minutes = max($0.minutes - minutesStep, minMinutes); $0.workout = nil }
            } label: {
                Image(systemName: "minus").font(.title2.weight(.semibold)).frame(width: stepButtonSize, height: stepButtonSize)
                    .background(Color.accentColor.opacity(0.16), in: Circle())
            }
            .disabled(form.minutes <= minMinutes)
            .accessibilityLabel(ex("ex_length_minus"))
            Spacer()
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text("\(form.minutes)").font(.system(size: bigMinutesSize, weight: .heavy)).monospacedDigit()
                Text(ex("ex_minutes_unit")).font(.headline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button {
                Haptics.selection()
                ride.updateForm { $0.minutes = min($0.minutes + minutesStep, maxMinutes); $0.workout = nil }
            } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).frame(width: stepButtonSize, height: stepButtonSize)
                    .background(Color.accentColor.opacity(0.16), in: Circle())
            }
            .disabled(form.minutes >= maxMinutes)
            .accessibilityLabel(ex("ex_length_plus"))
        }
        // a clean slider: it snaps to the step by itself
        Slider(
            value: Binding(
                get: { Double(form.minutes) },
                set: { value in ride.updateForm { $0.minutes = Self.snap(value); $0.workout = nil } },
            ),
            in: Double(minMinutes)...Double(maxMinutes), step: Double(minutesStep),
        )
        .accessibilityLabel(ex("ex_duration"))
        HStack(spacing: 8) {
            ForEach(quickMinutes, id: \.self) { minutes in
                RideChip(label: ex("ex_minutes_value", minutes), selected: form.minutes == minutes) {
                    ride.updateForm { $0.minutes = minutes; $0.workout = nil }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private static func snap(_ value: Double) -> Int {
        min(max(Int((value / Double(minutesStep)).rounded()) * minutesStep, minMinutes), maxMinutes)
    }
}

/// A style as a radio card: its mountain at the chosen length, its name and one line.
private struct StyleCard: View {
    let preset: PresetInfo
    let minutes: Int
    let settings: ExerciseSettings
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        let workout = exercisePreset(style: preset.id, minutes: UInt16(clamping: minutes), settings: settings)
        Button(action: onTap) {
            HStack(spacing: 12) {
                MountainProfile(profile: stylePreviewProfile(workout.segments), segments: workout.segments)
                    .frame(width: 88, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name).font(.subheadline.weight(.semibold))
                    Text(preset.id.descriptionText).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Taste

/// The taste questions under the genres, compact with smart defaults (big hits, any era, no artists): how famous,
/// which era, and folded away the artists liked (with the library's suggestions) and the ones never to play.
/// Every answer is a setting, saved as it changes, so the next ride starts from it.
private struct TasteBlock: View {
    let taste: RideTaste
    let suggestions: [String]
    let onTaste: ((inout RideTaste) -> Void) -> Void
    @State private var open = false

    var body: some View {
        let decades = exerciseDecades()
        VStack(alignment: .leading, spacing: 8) {
            Text(ex("ex_taste_popularity")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).padding(.top, 8)
            RideFlowLayout {
                ForEach([Popularity.hits, .mix, .discover], id: \.self) { p in
                    RideChip(label: p.displayName, selected: taste.popularity == p) { onTaste { $0.popularity = p } }
                }
            }
            Text(ex("ex_taste_era")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            RideFlowLayout {
                RideChip(label: ex("ex_era_any"), selected: taste.eras.isEmpty) { onTaste { $0.eras = [] } }
                ForEach(decades, id: \.self) { decade in
                    RideChip(label: decadeLabel(decade), selected: taste.eras.contains(decade)) {
                        onTaste { $0.eras = toggleDecade($0.eras, decade) }
                    }
                }
            }
            let count = taste.artists.count + taste.avoid.count
            Button {
                open.toggle()
            } label: {
                Label(
                    count > 0 ? ex("ex_taste_artists_count", count) : ex("ex_taste_artists"),
                    systemImage: open ? "chevron.up" : "chevron.down",
                )
                .frame(minHeight: 44)
            }
            if open { artists }
        }
    }

    @ViewBuilder
    private var artists: some View {
        let offered = suggestions.filter { s in !taste.artists.contains { $0.caseInsensitiveCompare(s) == .orderedSame } }
        Text(ex("ex_taste_like")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
        RideFlowLayout {
            ForEach(taste.artists, id: \.self) { artist in
                NameChip(name: artist) { onTaste { $0.artists.removeAll { $0 == artist } } }
            }
            ForEach(offered, id: \.self) { artist in
                Button { onTaste { $0.artists.append(artist) } } label: {
                    Label(artist, systemImage: "plus")
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Capsule().strokeBorder(Color.secondary.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ex("ex_taste_add_suggestion", artist))
            }
        }
        NameField(label: ex("ex_taste_like_add")) { name in onTaste { $0.artists.append(name) } }
        Text(ex("ex_taste_avoid")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
        if !taste.avoid.isEmpty {
            RideFlowLayout {
                ForEach(taste.avoid, id: \.self) { artist in
                    NameChip(name: artist) { onTaste { $0.avoid.removeAll { $0 == artist } } }
                }
            }
        }
        NameField(label: ex("ex_taste_avoid_add")) { name in onTaste { $0.avoid.append(name) } }
    }
}

/// A chosen artist: tapping removes it.
private struct NameChip: View {
    let name: String
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 6) {
                Text(name).lineLimit(1)
                Image(systemName: "xmark").font(.caption.weight(.bold))
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color.accentColor.opacity(0.22), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ex("ex_taste_remove", name))
    }
}

/// A one-line field that hands its text over on "Done" (the core trims, de-duplicates and caps the list).
private struct NameField: View {
    let label: String
    let onAdd: (String) -> Void
    @State private var text = ""

    var body: some View {
        TextField(label, text: $text)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .onSubmit {
                let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { onAdd(name) }
                text = ""
            }
            .padding(12)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - AI chat

/// The optional chat: the AI turns a sentence into a workout and a music wish; the form shows the result.
private struct RideChatBox: View {
    let chat: RideSession.Chat
    @Environment(RideSession.self) private var ride
    @State private var text = ""

    var body: some View {
        if !chat.started {
            Button {
                ride.startChat()
            } label: {
                Label(ex("ex_ai_chat"), systemImage: "sparkles")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.5)))
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(chat.lines) { line in
                    HStack {
                        if line.fromUser { Spacer(minLength: 40) }
                        Text(line.text)
                            .font(.callout)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(line.fromUser ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                        if !line.fromUser { Spacer(minLength: 40) }
                    }
                }
                if chat.thinking { ProgressView().frame(maxWidth: .infinity) }
                if let error = chat.error { Text(error).font(.footnote).foregroundStyle(.red) }
                RideFlowLayout {
                    ForEach(chat.replies, id: \.self) { reply in
                        Button(reply) { ride.say(reply) }
                            .buttonStyle(.bordered)
                            .disabled(chat.thinking)
                    }
                }
                HStack {
                    TextField(ex("ex_ai_say"), text: $text)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .disabled(chat.thinking)
                        .padding(12)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    Button(action: send) {
                        // the AI is answering: a spinner in place of the arrow
                        if chat.thinking {
                            ProgressView().frame(width: 44, height: 44)
                        } else {
                            Image(systemName: "arrow.up.circle.fill").font(.title).frame(width: 44, height: 44)
                        }
                    }
                    .disabled(chat.thinking || text.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel(ex("ex_ai_send"))
                }
            }
        }
    }

    private func send() {
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else { return }
        ride.say(said)
        text = ""
    }
}

// MARK: - Build bar

/// The pinned "Build my ride": a big gradient button; the first time it shows the health notice.
struct RideBuildBar: View {
    @Environment(RideSession.self) private var ride
    @State private var notice = false

    var body: some View {
        Button {
            Haptics.tap()
            if ride.settings.settings.healthNoticeSeen { ride.build() } else { notice = true }
        } label: {
            Label(ex("ex_build"), systemImage: "wand.and.stars")
        }
        .buttonStyle(GradientButtonStyle())
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
        .alert(ex("ex_health_title"), isPresented: $notice) {
            Button(ex("ex_health_ok")) {
                ride.settings.update { $0.healthNoticeSeen = true }
                ride.build()
            }
            Button(ex("ex_cancel"), role: .cancel) {}
        } message: {
            Text(exerciseHealthNotice(language: Language.tag))
        }
    }
}

// MARK: - AI availability

private struct RideHasAiKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Bool = { false }
}

extension EnvironmentValues {
    /// Whether an AI provider is set up (Android `app.ai.hasProvider()`); the integrator provides it:
    /// `.environment(\.rideHasAi, { ai.hasProvider })`.
    var rideHasAi: @MainActor () -> Bool {
        get { self[RideHasAiKey.self] }
        set { self[RideHasAiKey.self] = newValue }
    }
}
