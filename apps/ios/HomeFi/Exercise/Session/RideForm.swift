import Foundation

extension RideSession {
    /// The choices of the setup screen, kept while the ride is built so "back" loses nothing. Android `RideForm`.
    struct Form: Equatable {
        var minutes: Int
        var style: PresetId
        var genres: Set<String> = []
        var mix = false
        var sentence = ""
        var useAi = false
        /// The workout the AI chat designed; nil builds `style` at `minutes`.
        var workout: RideWorkout?

        /// `taste` is the saved setting (the setup's taste chips edit the settings, not the form).
        func toRequest(taste: RideTaste) -> RideRequest {
            RideRequest(
                minutes: UInt16(clamping: minutes), style: style,
                // sorted: the same choices always give the same request (a Set has no order)
                wish: MusicWish(genres: genres.sorted(), mix: mix,
                                sentence: sentence.trimmingCharacters(in: .whitespacesAndNewlines), taste: taste),
                workout: workout)
        }

        /// The form of a request (a chat turn, a saved ride), keeping the AI switch.
        mutating func apply(_ request: RideRequest) {
            minutes = Int(request.minutes)
            style = request.style
            genres = Set(request.wish.genres)
            mix = request.wish.mix
            sentence = request.wish.sentence
            workout = request.workout
        }
    }
}
