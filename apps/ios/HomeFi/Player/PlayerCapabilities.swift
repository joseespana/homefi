import Foundation

/// What the player view uses when `PlayerController` offers it. The view asks with `as?`, so each
/// feature shows up the moment the controller conforms, with no change to the player's views.

/// Remove a song from the queue and drag it elsewhere.
@MainActor
protocol QueueEditing: AnyObject {
    func removeFromQueue(at index: Int)
    /// Same contract as `List.onMove`.
    func moveInQueue(from source: IndexSet, to destination: Int)
}

enum PlayerRepeatMode: Equatable { case off, all, one }

/// Shuffle and repeat buttons.
@MainActor
protocol ShuffleRepeatControlling: AnyObject {
    var isShuffled: Bool { get }
    var repeatMode: PlayerRepeatMode { get }
    func toggleShuffle()
    func cycleRepeat()
}
