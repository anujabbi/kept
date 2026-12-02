import Foundation
import SwiftUI

/// Turns SVG path data (the `d` attribute) into a `Path`, so the Android app's icon and Sprig path
/// strings can be used verbatim. Supports every path command: M L H V C S Q T A Z, absolute and
/// relative, with the compact number forms SVG allows ("1.5.5", "10-5", arc flags run together).
///
/// Parsing is not free. Parse each string once and keep the `Path` (a `static let`), then scale or
/// offset it with `applying(_:)` when drawing.
public enum SVGPath {
    public static func path(_ data: String) -> Path {
        var parser = Parser(data)
        return parser.parse()
    }

    private struct Parser {
        private let bytes: [UInt8]
        private var index = 0
        private var path = Path()
        private var current = CGPoint.zero
        private var subpathStart = CGPoint.zero
        /// The last control point, for the reflected control of S and T. Nil unless the previous
        /// command was a curve of the matching kind.
        private var lastCubicControl: CGPoint?
        private var lastQuadControl: CGPoint?

        init(_ data: String) { bytes = Array(data.utf8) }

        mutating func parse() -> Path {
            var command: UInt8 = 0
            while true {
                skipSeparators()
                guard index < bytes.count else { break }
                if isCommand(bytes[index]) {
                    command = bytes[index]
                    index += 1
                } else if command == 0 {
                    break  // Data must start with a command.
                } else if command == UInt8(ascii: "M") {
                    command = UInt8(ascii: "L")  // Extra pairs after a moveto are linetos.
                } else if command == UInt8(ascii: "m") {
                    command = UInt8(ascii: "l")
                }
                guard run(command) else { break }
            }
            return path
        }

        /// Runs one command with one set of arguments. False when the data runs out or is malformed.
        private mutating func run(_ command: UInt8) -> Bool {
            let relative = command >= UInt8(ascii: "a")
            let base = relative ? current : .zero
            var keepCubic = false
            var keepQuad = false
            switch Character(UnicodeScalar(command)).uppercased() {
            case "M":
                guard let p = point(base) else { return false }
                path.move(to: p)
                current = p
                subpathStart = p
            case "L":
                guard let p = point(base) else { return false }
                path.addLine(to: p)
                current = p
            case "H":
                guard let x = number() else { return false }
                current = CGPoint(x: (relative ? current.x : 0) + x, y: current.y)
                path.addLine(to: current)
            case "V":
                guard let y = number() else { return false }
                current = CGPoint(x: current.x, y: (relative ? current.y : 0) + y)
                path.addLine(to: current)
            case "C":
                guard let c1 = point(base), let c2 = point(base), let p = point(base) else { return false }
                path.addCurve(to: p, control1: c1, control2: c2)
                lastCubicControl = c2
                keepCubic = true
                current = p
            case "S":
                guard let c2 = point(base), let p = point(base) else { return false }
                path.addCurve(to: p, control1: reflected(lastCubicControl), control2: c2)
                lastCubicControl = c2
                keepCubic = true
                current = p
            case "Q":
                guard let c = point(base), let p = point(base) else { return false }
                path.addQuadCurve(to: p, control: c)
                lastQuadControl = c
                keepQuad = true
                current = p
            case "T":
                guard let p = point(base) else { return false }
                let c = reflected(lastQuadControl)
                path.addQuadCurve(to: p, control: c)
                lastQuadControl = c
                keepQuad = true
                current = p
            case "A":
                guard let rx = number(), let ry = number(), let rotation = number(),
                      let largeArc = flag(), let sweep = flag(), let p = point(base) else { return false }
                arc(to: p, rx: rx, ry: ry, rotationDegrees: rotation, largeArc: largeArc, sweep: sweep)
                current = p
            case "Z":
                path.closeSubpath()
                current = subpathStart
            default:
                return false
            }
            if !keepCubic { lastCubicControl = nil }
            if !keepQuad { lastQuadControl = nil }
            return true
        }

        private func reflected(_ control: CGPoint?) -> CGPoint {
            guard let control else { return current }
            return CGPoint(x: 2 * current.x - control.x, y: 2 * current.y - control.y)
        }

        /// An elliptical arc from the current point, as cubic curves (SVG 1.1, appendix F.6).
        private mutating func arc(to end: CGPoint, rx: CGFloat, ry: CGFloat, rotationDegrees: CGFloat, largeArc: Bool, sweep: Bool) {
            let start = current
            guard start != end else { return }
            var rx = abs(rx), ry = abs(ry)
            guard rx > 0, ry > 0 else {
                path.addLine(to: end)
                return
            }
            let phi = rotationDegrees * .pi / 180
            let cosPhi = cos(phi), sinPhi = sin(phi)
            let dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2
            let x1 = cosPhi * dx + sinPhi * dy
            let y1 = -sinPhi * dx + cosPhi * dy
            let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
            if lambda > 1 {
                rx *= sqrt(lambda)
                ry *= sqrt(lambda)
            }
            let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
            let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
            let scale = (largeArc == sweep ? -1 : 1) * sqrt(max(0, numerator / denominator))
            let cxp = scale * rx * y1 / ry
            let cyp = -scale * ry * x1 / rx
            let centre = CGPoint(
                x: cosPhi * cxp - sinPhi * cyp + (start.x + end.x) / 2,
                y: sinPhi * cxp + cosPhi * cyp + (start.y + end.y) / 2
            )
            let startAngle = atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
            var delta = atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx) - startAngle
            if sweep, delta < 0 { delta += 2 * .pi }
            if !sweep, delta > 0 { delta -= 2 * .pi }

            let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
            let step = delta / CGFloat(segments)
            let handle = 4 / 3 * tan(step / 4)
            func onEllipse(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: centre.x + rx * cosPhi * x - ry * sinPhi * y, y: centre.y + rx * sinPhi * x + ry * cosPhi * y)
            }
            for i in 0..<segments {
                let a = startAngle + step * CGFloat(i)
                let b = a + step
                path.addCurve(
                    to: i == segments - 1 ? end : onEllipse(cos(b), sin(b)),
                    control1: onEllipse(cos(a) - handle * sin(a), sin(a) + handle * cos(a)),
                    control2: onEllipse(cos(b) + handle * sin(b), sin(b) - handle * cos(b))
                )
            }
        }

        // MARK: Scanning

        private func isCommand(_ byte: UInt8) -> Bool {
            switch byte | 0x20 {  // lower-case
            case UInt8(ascii: "m"), UInt8(ascii: "l"), UInt8(ascii: "h"), UInt8(ascii: "v"), UInt8(ascii: "c"),
                 UInt8(ascii: "s"), UInt8(ascii: "q"), UInt8(ascii: "t"), UInt8(ascii: "a"), UInt8(ascii: "z"):
                return byte >= UInt8(ascii: "A")
            default:
                return false
            }
        }

        private mutating func skipSeparators() {
            while index < bytes.count {
                switch bytes[index] {
                case UInt8(ascii: " "), UInt8(ascii: ","), UInt8(ascii: "\n"), UInt8(ascii: "\t"), UInt8(ascii: "\r"): index += 1
                default: return
                }
            }
        }

        private mutating func point(_ base: CGPoint) -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return CGPoint(x: base.x + x, y: base.y + y)
        }

        /// An arc flag is a single 0 or 1, and may have no separator after it.
        private mutating func flag() -> Bool? {
            skipSeparators()
            guard index < bytes.count, bytes[index] == UInt8(ascii: "0") || bytes[index] == UInt8(ascii: "1") else { return nil }
            defer { index += 1 }
            return bytes[index] == UInt8(ascii: "1")
        }

        private mutating func number() -> CGFloat? {
            skipSeparators()
            let start = index
            func isDigit(_ i: Int) -> Bool { i < bytes.count && bytes[i] >= UInt8(ascii: "0") && bytes[i] <= UInt8(ascii: "9") }
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") || bytes[index] == UInt8(ascii: "+") { index += 1 }
            while isDigit(index) { index += 1 }
            if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
                index += 1
                while isDigit(index) { index += 1 }
            }
            if index < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "e") {
                var probe = index + 1
                if probe < bytes.count, bytes[probe] == UInt8(ascii: "-") || bytes[probe] == UInt8(ascii: "+") { probe += 1 }
                if isDigit(probe) {
                    index = probe
                    while isDigit(index) { index += 1 }
                }
            }
            guard index > start, let value = Double(String(decoding: bytes[start..<index], as: UTF8.self)) else {
                index = start
                return nil
            }
            return CGFloat(value)
        }
    }
}
