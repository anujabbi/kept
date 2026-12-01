// Compose's `FlowRow` as the Settings pages use it. A layout of Android's own, so there is no
// Kotlin file behind this one.

import SwiftUI

/// Children in rows, left to right, starting a new row when the next child does not fit. Each
/// child is offered the whole width, so a text wider than the row wraps inside itself.
///
/// - `arrangement` places a row's children: from the start, centred, or with the room between
///   them (`spaceBetween`: a child alone on its row sits at the start).
/// - `spacing` is the least room between two children of a row, `lineSpacing` the room between rows.
/// - A row is as tall as its tallest child; a child sits at the row's top unless it carries
///   `flowAlignment(_:)`.
struct SettingsFlowRow: Layout {
    enum Arrangement {
        case start, center, end, spaceBetween
    }

    var arrangement: Arrangement = .start
    var spacing = 0.0
    var lineSpacing = 0.0

    private struct Row {
        var items: [(index: Int, size: CGSize)] = []
        var width = 0.0
        var height = 0.0
    }

    private func rows(_ subviews: Subviews, width: Double?) -> [Row] {
        let limit = width ?? .infinity
        var rows: [Row] = []
        var row = Row()
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(ProposedViewSize(width: width.map { CGFloat($0) }, height: nil))
            let next = row.items.isEmpty ? Double(size.width) : row.width + spacing + Double(size.width)
            if !row.items.isEmpty, next > limit + 0.01 {
                rows.append(row)
                row = Row()
                row.width = Double(size.width)
            } else {
                row.width = next
            }
            row.items.append((index, size))
            row.height = max(row.height, Double(size.height))
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }

    private func width(_ proposal: ProposedViewSize) -> Double? {
        proposal.width.flatMap { $0.isFinite ? Double($0) : nil }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let offered = width(proposal)
        let rows = rows(subviews, width: offered)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * Double(max(rows.count - 1, 0))
        let widest = rows.map(\.width).max() ?? 0
        // Anything but a start arrangement spreads over the width it is given.
        let width = arrangement == .start ? widest : offered ?? widest
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(subviews, width: Double(bounds.width))
        var y = Double(bounds.minY)
        for row in rows {
            let room = max(Double(bounds.width) - row.width, 0)
            var x = Double(bounds.minX)
            var gap = spacing
            switch arrangement {
            case .start: break
            case .center: x += room / 2
            case .end: x += room
            case .spaceBetween: if row.items.count > 1 { gap += room / Double(row.items.count - 1) }
            }
            for item in row.items {
                let subview = subviews[item.index]
                let dy: Double = switch subview[FlowAlignmentKey.self] {
                case .top: 0
                case .center: (row.height - Double(item.size.height)) / 2
                case .bottom: row.height - Double(item.size.height)
                }
                subview.place(at: CGPoint(x: x, y: y + dy), anchor: .topLeading, proposal: ProposedViewSize(item.size))
                x += Double(item.size.width) + gap
            }
            y += row.height + lineSpacing
        }
    }
}

/// Where a child sits in its row of a `SettingsFlowRow`.
enum FlowAlignment {
    case top, center, bottom
}

private struct FlowAlignmentKey: LayoutValueKey {
    static let defaultValue = FlowAlignment.top
}

extension View {
    /// Compose's `Modifier.align(Alignment.CenterVertically)` inside a flow row.
    func flowAlignment(_ alignment: FlowAlignment) -> some View { layoutValue(key: FlowAlignmentKey.self, value: alignment) }
}
