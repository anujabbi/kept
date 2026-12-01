// Port of core/ui/sprig/SprigView.kt.

import KeptCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The Daybreak Sprig (spec, Sprig (Daybreak)). Size it with `.frame`. At 100pt and over it
/// animates on one frame clock, paused when it leaves the screen, is scrolled out of view or
/// the app goes to the background, and reacts to touch: follow, tap to hop, triple tap to tickle,
/// drag to pet, sleep after 12 seconds untouched. With reduce motion on it does not sway, hop or
/// wobble, but poses, blinks, petting and sleep still change.
///
/// `saturation` (0 to 1) drains the colour, as the break screen does over its countdown.
///
/// `motion` is hoisted for tests; screens leave it alone.
///
/// As on Android, the drawing is not cut off at the view's edges: a hop carries the sprout above
/// the frame. And a touch on a live Sprig is Sprig's: a tap gesture on a view around it does not
/// also fire, unless it is attached as a simultaneous gesture.
public struct SprigView: View {
    /// Sprigs smaller than this (lists, rows) are drawn still and do not take touches.
    public static let sprigAnimateMin = 100.0

    private let form: SprigForm
    private let pose: SprigPose
    private let wilted: Bool
    private let tear: Bool
    private let silhouetteAlpha: Double?
    private let animate: Bool
    private let hoisted: SprigMotion?
    private let saturation: Double

    @State private var own = SprigMotion()
    @State private var loop = SprigLoop()
    @State private var appeared = false
    @State private var inView = true
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale

    /// `motion` nil means the view keeps its own for as long as it is on screen.
    public init(
        form: SprigForm,
        pose: SprigPose,
        wilted: Bool = false,
        tear: Bool = false,
        silhouetteAlpha: Double? = nil,
        animate: Bool = true,
        motion: SprigMotion? = nil,
        saturation: Double = 1
    ) {
        self.form = form
        self.pose = pose
        self.wilted = wilted
        self.tear = tear
        self.silhouetteAlpha = silhouetteAlpha
        self.animate = animate
        self.hoisted = motion
        self.saturation = saturation
    }

    private var motion: SprigMotion { hoisted ?? own }

    public var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let big = min(size.width, size.height) >= Self.sprigAnimateMin
            let live = animate && big && silhouetteAlpha == nil
            let running = live && scenePhase != .background && appeared && inView
            let motion = motion
            let _ = motion.still = reduce || !live
            if live {
                // The one frame clock. Each tick steps the motion and redraws the canvas.
                TimelineView(.animation(paused: !running)) { timeline in
                    let frame = loop.frame(at: timeline.date, spec: spec, motion: motion)
                    canvas(frame, size)
                        // Its own focus stop, so inside a button VoiceOver's double tap hops Sprig
                        // instead of pressing the button.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(description(asleep: frame.asleep))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction {
                            motion.poke()
                            SprigHaptics.hop()
                        }
                }
                .contentShape(Rectangle())
                .gesture(touch(size))
                .onChange(of: touching) { _, down in
                    // A touch the system took away never ends, it just stops.
                    if !down { lift() }
                }
                .onChange(of: running) { loop.last = nil }
            } else {
                canvas(SprigFrame.of(pose: pose, stage: SprigLook.stage(form), outfit: SprigLook.outfit(form), tear: tear, s: motion), size)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(description(asleep: false))
            }
        }
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
        .onGeometryChange(for: Bool.self) { $0.isVisibleInWindow() } action: { inView = $0 }
    }

    private var spec: SprigSpec {
        SprigSpec(form: form, pose: pose, wilted: wilted, tear: tear, silhouetteAlpha: silhouetteAlpha, saturation: saturation)
    }

    private func description(asleep: Bool) -> String {
        SprigLook.contentDescription(form: form, pose: asleep ? .sleep : pose, wilted: wilted)
    }

    /// The drawing, laid out at `size` but on a canvas that reaches past it above and to the
    /// sides, because a canvas cannot draw outside itself and Sprig hops out of its box.
    private func canvas(_ frame: SprigFrame, _ size: CGSize) -> some View {
        let unit = min(size.width, size.height) / 120
        let side = Self.overflowSide * unit
        let top = Self.overflowTop * unit
        let wilted = wilted
        let silhouetteAlpha = silhouetteAlpha
        let saturation = saturation
        return Canvas { context, _ in
            var context = context
            context.translateBy(x: side, y: top)
            context.drawSprigFrame(frame: frame, size: size, wilted: wilted, silhouetteAlpha: silhouetteAlpha, saturation: saturation)
        }
        .padding(EdgeInsets(top: -top, leading: -side, bottom: 0, trailing: -side))
        .allowsHitTesting(false)
        .frame(width: size.width, height: size.height)
    }

    /// How far past the view the canvas reaches, in the art's units. The drawing's clip allows 80
    /// above and 60 to each side; the furthest anything gets (a hop on top of a cheer bounce,
    /// stretched and leaning) is about 23 above and 8 to the side, so this cuts nothing off and
    /// keeps the canvas, which is redrawn every frame, from being three times the view.
    private static let overflowTop = 40.0
    private static let overflowSide = 20.0

    private func touch(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                let fx = value.location.x / max(size.width, 1)
                let fy = value.location.y / max(size.height, 1)
                if let previous = loop.finger {
                    // The motion counts a drag in pixels, as Android's pointer events report it.
                    let moved = abs(value.location.x - previous.x) + abs(value.location.y - previous.y)
                    motion.move(fx: fx, fy: fy, dragPx: moved * displayScale)
                } else {
                    motion.press(Int(value.time.timeIntervalSinceReferenceDate * 1000))
                    SprigHaptics.hop()
                    motion.move(fx: fx, fy: fy, dragPx: 0)
                }
                loop.finger = value.location
            }
            .onEnded { _ in lift() }
    }

    private func lift() {
        loop.finger = nil
        motion.release()
    }
}

/// What the view remembers between frames and touch events without redrawing when it changes.
@MainActor
private final class SprigLoop {
    /// When the last frame was, or nil when the next frame is the first after a pause.
    var last: Date?
    /// Where the finger was at the last touch event, or nil when it is up.
    var finger: CGPoint?

    /// Steps `motion` to `now` and returns the frame to draw.
    func frame(at now: Date, spec: SprigSpec, motion: SprigMotion) -> SprigFrame {
        if last != now {
            motion.step(last.map { now.timeIntervalSince($0) } ?? 0)
            last = now
        }
        return SprigFrame.of(pose: spec.pose, stage: SprigLook.stage(spec.form), outfit: SprigLook.outfit(spec.form), tear: spec.tear, s: motion)
    }
}

/// A Sprig hop ticks (Android's `CLOCK_TICK`): the selection tap on an iPhone, nothing on a Mac.
@MainActor
private enum SprigHaptics {
    #if canImport(UIKit)
    private static let generator = UISelectionFeedbackGenerator()
    #endif

    static func hop() {
        #if canImport(UIKit)
        generator.selectionChanged()
        generator.prepare()
        #endif
    }
}

extension GeometryProxy {
    /// True while some of this view is on screen: it has a size and, inside a scroll view, some of
    /// it is in the viewport. A Sprig scrolled out of view stays in the view tree, so this is how
    /// its frame clock knows to stop.
    func isVisibleInWindow() -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        guard let viewport = bounds(of: .scrollView) else { return true }
        let shown = viewport.intersection(CGRect(origin: .zero, size: size))
        return !shown.isNull && shown.width > 0 && shown.height > 0
    }
}
