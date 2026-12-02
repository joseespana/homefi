import SwiftUI

private let cardCorner: CGFloat = 10
/// About 30 frames a second while the beacon moves.
private let frameInterval: TimeInterval = 1.0 / 30

/// The course as a mountain (docs/MOUNTAIN.md): [profile] is the core's elevation curve and [segments] the parts
/// (nil for a saved ride's mini: neutral zone). With a [marker] it is the live ride: the rider's dot and beacon
/// sit on the ridge, the next different part is pinned. Without one the whole course is lit (plan, style card,
/// summary, My rides). The look, the rider and the summit labels are the rider's settings; the beacon blinks only
/// when motion is allowed and the ride is not [paused].
struct MountainProfile: View {
    let profile: [ProfilePoint]
    var marker: ProfilePoint?
    var segments: [RideSegment]?
    var paused = false
    var hotPoints: [HotPoint] = []

    @Environment(RideSession.self) private var ride
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var layers: CourseLayers?
    @State private var model: CourseModel

    init(profile: [ProfilePoint], marker: ProfilePoint? = nil, segments: [RideSegment]? = nil, paused: Bool = false, hotPoints: [HotPoint] = []) {
        self.profile = profile
        self.marker = marker
        self.segments = segments
        self.paused = paused
        self.hotPoints = hotPoints
        _model = State(initialValue: CourseModel(profile: profile, segments: segments))
    }

    private struct LayersKey: Hashable {
        let size: CGSize
        let look: CourseLook
        let signature: Int
        let scale: CGFloat
    }

    var body: some View {
        let settings = ride.settings.settings
        GeometryReader { geo in
            let key = LayersKey(size: geo.size, look: settings.courseLook, signature: model.signature, scale: displayScale)
            Group {
                if profile.count < 2 || geo.size.width < 8 || geo.size.height < 8 {
                    Color.clear
                } else {
                    scene(settings: settings)
                }
            }
            .task(id: key) {
                guard profile.count >= 2, geo.size.width >= 8, geo.size.height >= 8 else { return }
                layers = buildCourseLayers(model, look: key.look, size: geo.size, scale: displayScale)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cardCorner))
        .accessibilityElement()
        .accessibilityLabel(description(settings))
        .accessibilityAddTraits(.isImage)
        // a changed course (ride again, new songs) rebuilds the model; the layers follow by their key
        .onChange(of: profile) { _, _ in model = CourseModel(profile: profile, segments: segments) }
        .onChange(of: segments?.map(\.seconds)) { _, _ in model = CourseModel(profile: profile, segments: segments) }
    }

    @ViewBuilder
    private func scene(settings: ExerciseSettings) -> some View {
        let elapsed = marker.map { CGFloat($0.tS) }
        let current = elapsed.map { partIndexAt(model.parts, $0) }
        let pinPart = current.map { nextDifferent(model.parts, $0) }.flatMap { $0 >= 0 ? $0 : nil }
        let pinText = pinPart.map { i -> String in
            let part = model.parts[i]
            let name = part.kind?.displayName ?? ""
            return "\(name) \(mmss(part.startS - (elapsed ?? 0)))".trimmingCharacters(in: .whitespaces)
        } ?? ""
        // the tags show only while the climbs' steps are on
        let tags = settings.climbSteps > 0 ? hotPoints : []
        let animate = !reduceMotion && elapsed != nil && !paused
        if let layers {
            TimelineView(.animation(minimumInterval: frameInterval, paused: !animate)) { timeline in
                Canvas { ctx, size in
                    let course = CourseScene(
                        ridden: elapsed, current: current, pinPart: pinPart, pinText: pinText,
                        summits: settings.courseSummits,
                        clock: animate ? CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)) : nil,
                        rider: settings.courseRider, hotPoints: tags, paused: paused,
                    )
                    drawCourse(&ctx, size: size, layers: layers, model: model, scene: course)
                }
            }
        } else {
            Color.clear
        }
    }

    private func description(_ settings: ExerciseSettings) -> String {
        let total = mmss(model.totalS)
        guard let elapsed = marker.map({ CGFloat($0.tS) }) else { return ex("ex_mountain_cd", total) }
        let kind = model.parts.isEmpty ? nil : model.parts[partIndexAt(model.parts, elapsed)].kind
        let base = ex("ex_mountain_cd_live", mmss(elapsed), total, kind?.displayName ?? "")
        let steps = settings.climbSteps > 0 ? hotPoints.count : 0
        return steps == 0 ? base : base + " " + ex("ex_mountain_steps", steps)
    }
}
