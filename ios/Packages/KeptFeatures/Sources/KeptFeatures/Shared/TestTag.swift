import SwiftUI

// Android's `Modifier.testTag("x")`. Its tests find a node by tag and read where it is laid out;
// here a tag is the view's accessibility identifier, and its bounds travel up as a preference so
// a render test can read them the same way. No Kotlin file behind this one.

/// The bounds of every tagged view below, by tag. Read it with `backgroundPreferenceValue` and a
/// `GeometryReader`.
struct TestTagBounds: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Tags the view for tests: `tag` is its accessibility identifier, and its bounds are
    /// published under `tag` in `TestTagBounds`.
    func testTag(_ tag: String) -> some View {
        // Added to what the views inside publish, which setting the preference would replace.
        accessibilityIdentifier(tag).transformAnchorPreference(key: TestTagBounds.self, value: .bounds) { $0[tag] = $1 }
    }

    /// Publishes the view's bounds under `tag` in `TestTagBounds` and names nothing. For a
    /// container a test measures: `testTag` on one would hand its identifier down to every element
    /// inside it, over their own.
    func testBounds(_ tag: String) -> some View {
        transformAnchorPreference(key: TestTagBounds.self, value: .bounds) { $0[tag] = $1 }
    }
}
