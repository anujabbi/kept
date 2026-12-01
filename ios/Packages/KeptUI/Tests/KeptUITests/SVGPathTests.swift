import SwiftUI
import Testing
@testable import KeptUI

struct SVGPathTests {
    private func bounds(_ data: String) -> CGRect { SVGPath.path(data).boundingRect }

    private func close(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 0.01) -> Bool {
        abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance
            && abs(a.maxX - b.maxX) < tolerance && abs(a.maxY - b.maxY) < tolerance
    }

    @Test func linesAbsoluteAndRelative() {
        #expect(close(bounds("M2 3 L10 3 L10 9 Z"), CGRect(x: 2, y: 3, width: 8, height: 6)))
        #expect(close(bounds("m2 3 l8 0 0 6 z"), CGRect(x: 2, y: 3, width: 8, height: 6)))
        #expect(close(bounds("M2 3 H10 V9 h-8 v-6"), CGRect(x: 2, y: 3, width: 8, height: 6)))
        // Extra pairs after M are linetos.
        #expect(close(bounds("M0 0 4 0 4 4"), CGRect(x: 0, y: 0, width: 4, height: 4)))
    }

    @Test func compactNumbers() {
        #expect(close(bounds("M1.5.5L10-5"), CGRect(x: 1.5, y: -5, width: 8.5, height: 5.5)))
        #expect(close(bounds("M1e1,2E0 l-1e1 -2"), CGRect(x: 0, y: 0, width: 10, height: 2)))
    }

    @Test func sprigBodyOutline() {
        // The Sprig body from `SprigArt.kt`: a dome from x 16 to 104 topping out at y 34.
        let body = bounds("M16 160 V84 C16 52 34 34 60 34 C86 34 104 52 104 84 V160 Z")
        #expect(close(body, CGRect(x: 16, y: 34, width: 88, height: 126)))
    }

    @Test func smoothCurvesReflectThePreviousControl() {
        // S after C mirrors the second control point, so this S-curve is symmetric about (10, 0).
        let path = SVGPath.path("M0 0 C0 10 10 10 10 0 S20 -10 20 0")
        #expect(close(path.boundingRect, CGRect(x: 0, y: -7.5, width: 20, height: 15)))
        // T after Q does the same for quadratics.
        let quad = SVGPath.path("M0 0 Q5 10 10 0 T20 0")
        #expect(close(quad.boundingRect, CGRect(x: 0, y: -5, width: 20, height: 10)))
    }

    @Test func arcsDrawCircles() {
        // Two half-circle arcs make a circle of radius 5 centred on (5, 5).
        #expect(close(bounds("M0 5 A5 5 0 1 1 10 5 A5 5 0 1 1 0 5 Z"), CGRect(x: 0, y: 0, width: 10, height: 10)))
        // Relative, with the flags run together as minifiers write them.
        #expect(close(bounds("M0 5a5 5 0 1110 0a5 5 0 11-10 0z"), CGRect(x: 0, y: 0, width: 10, height: 10)))
        // The sweep flag picks the side: a quarter turn above or below the chord.
        #expect(close(bounds("M0 0 A10 10 0 0 1 10 10"), CGRect(x: 0, y: 0, width: 10, height: 10)))
        let clockwise = SVGPath.path("M0 0 A10 10 0 0 1 10 10")
        let anticlockwise = SVGPath.path("M0 0 A10 10 0 0 0 10 10")
        #expect(clockwise.contains(CGPoint(x: 7, y: 4)) && !clockwise.contains(CGPoint(x: 4, y: 7)))
        #expect(anticlockwise.contains(CGPoint(x: 4, y: 7)) && !anticlockwise.contains(CGPoint(x: 7, y: 4)))
        // Radii too small for the chord are scaled up to fit, per the SVG spec.
        #expect(close(bounds("M0 0 A1 1 0 0 1 10 0"), CGRect(x: 0, y: -5, width: 10, height: 5)))
    }

    @Test func malformedDataStopsWithoutCrashing() {
        #expect(SVGPath.path("").isEmpty)
        #expect(SVGPath.path("10 10").isEmpty)
        #expect(close(bounds("M0 0 L5 5 L"), CGRect(x: 0, y: 0, width: 5, height: 5)))
    }
}
