// Port of core/ui/TimeSlider.kt.

import SwiftUI

private typealias D = DaybreakColors

private let thumbWidth = 30.0

/// A time on a slider (issue #218): `steps` + 1 positions, `index` the one shown. Purple track and
/// thumb on a pale track; the `labels` sit under it at their fraction of the width (the end ones
/// flush with the ends). VoiceOver reads `label` and the time (`valueText`), not a percentage.
public struct TimeSlider: View {
    private let index: Int
    private let steps: Int
    private let label: String
    private let valueText: String
    private let labels: [(Double, String)]
    private let onChange: (Int) -> Void
    private let tag: String
    @Environment(\.keptFontScale) private var fontScale

    public init(index: Int, steps: Int, label: String, valueText: String, labels: [(Double, String)], onChange: @escaping (Int) -> Void, tag: String = "time_slider") {
        self.index = index
        self.steps = steps
        self.label = label
        self.valueText = valueText
        self.labels = labels
        self.onChange = onChange
        self.tag = tag
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // A round thumb in a 30 × 48pt box, so the slider is 48pt tall to touch.
            GeometryReader { geometry in
                let width = geometry.size.width
                Canvas { context, size in draw(in: context, size: size) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { set(at: $0.location.x, width: width) })
            }
            .frame(height: 48)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(valueText)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(to: index + 1)
                case .decrement: step(to: index - 1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier(tag)

            let base = DaybreakType.smallLabel.copy(fontWeight: .semiBold)
            GeometryReader { geometry in
                let width = geometry.size.width
                let style = fitted(base, width: width)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { _, entry in
                        KeptText(entry.1, style: style, color: D.muted, textAlign: .center, softWrap: false, maxLines: 1).fixedSize()
                            .offset(x: labelX(at: entry.0, w: style.width(text: entry.1, fontScale: fontScale), width: width))
                    }
                }
            }
            .frame(height: 1.2 * base.scaledFontSize(fontScale: fontScale))
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            .accessibilityIdentifier("\(tag)_labels")
        }
        .frame(maxWidth: .infinity)
    }

    private var fraction: Double { steps > 0 ? Double(min(max(index, 0), steps)) / Double(steps) : 0 }

    private func step(to i: Int) {
        let clamped = min(max(i, 0), steps)
        if clamped != index { onChange(clamped) }
    }

    /// The thumb's centre runs half a thumb in from each end; a touch picks the nearest position.
    private func set(at x: Double, width: Double) {
        let run = width - thumbWidth
        guard run > 0, steps > 0 else { return }
        step(to: Int((min(max((x - thumbWidth / 2) / run, 0), 1) * Double(steps)).rounded()))
    }

    /// A thin track with no gap at the thumb, a dot at every position, and the thumb: white with
    /// a 2pt purple ring and a purple centre.
    private func draw(in context: GraphicsContext, size: CGSize) {
        let trackHeight = 6.0
        let left = thumbWidth / 2
        let right = size.width - thumbWidth / 2
        guard right > left else { return }
        let y = size.height / 2
        let thumbX = left + (right - left) * fraction
        let corner = trackHeight / 2
        let inside = 2.0
        func track(from x0: Double, to x1: Double, leading: Double, trailing: Double) -> Path {
            Path(
                roundedRect: CGRect(x: x0, y: y - trackHeight / 2, width: x1 - x0, height: trackHeight),
                cornerRadii: RectangleCornerRadii(topLeading: leading, bottomLeading: leading, bottomTrailing: trailing, topTrailing: trailing),
                style: .circular
            )
        }
        if thumbX < right - corner {
            context.fill(track(from: thumbX, to: right, leading: inside, trailing: corner), with: .color(D.purpleTint))
        }
        if thumbX - left > corner {
            context.fill(track(from: left, to: thumbX, leading: corner, trailing: inside), with: .color(D.purple))
        }
        if steps > 0 {
            for i in 0...steps {
                let x = left + corner + (right - left - 2 * corner) * Double(i) / Double(steps)
                context.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(D.purpleDone))
            }
        }
        let thumb = CGRect(x: thumbX - 15, y: y - 15, width: 30, height: 30)
        context.fill(Path(ellipseIn: thumb), with: .color(D.white))
        context.stroke(Path(ellipseIn: thumb.insetBy(dx: 1, dy: 1)), with: .color(D.purple), lineWidth: 2)
        context.fill(Path(ellipseIn: thumb.insetBy(dx: 4, dy: 4)), with: .color(D.purple))
    }

    /// At a large font on a narrow screen the labels step down in size together rather than
    /// run into each other, as the lock window's bar labels do.
    private func fitted(_ base: KeptTextStyle, width: Double) -> KeptTextStyle {
        func scaled(_ k: Double) -> KeptTextStyle { base.copy(fontSize: base.fontSize * k, lineHeight: base.lineHeight * k) }
        func fits(_ style: KeptTextStyle) -> Bool {
            let spans = labels.map { at, text -> (Double, Double) in
                let w = style.width(text: text, fontScale: fontScale)
                let x = labelX(at: at, w: w, width: width)
                return (x, x + w)
            }
            return zip(spans, spans.dropFirst()).allSatisfy { a, b in a.1 + 6 <= b.0 }
        }
        var k = 1.0
        while k > 0.4, !fits(scaled(k)) { k -= 0.05 }
        return scaled(k)
    }

    /// A label centred under its point on the track (the thumb's centre runs half a thumb in from each end), kept inside the row.
    private func labelX(at: Double, w: Double, width: Double) -> Double {
        let half = thumbWidth / 2
        let centre = half + (width - 2 * half) * at
        return min(max((centre - w / 2).rounded(), 0), max((width - w).rounded(), 0))
    }
}

/// A time shown large over its slider: 44/800 with tabular figures.
public let BigTimeStyle = DaybreakType.headline.copy(fontSize: 44, lineHeight: 48, fontFeatureSettings: "tnum")

/// A sentence with its bold parts in ink, as the copy objects split them.
public func boldParts(_ parts: [(String, Bool)]) -> AnnotatedString {
    AnnotatedString(parts.map { text, bold in
        bold ? AnnotatedString.Span(text, fontWeight: .bold, color: D.ink) : AnnotatedString.Span(text)
    })
}
