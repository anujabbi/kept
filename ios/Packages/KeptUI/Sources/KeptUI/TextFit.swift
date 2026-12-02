// Port of core/ui/TextFit.kt.

import Foundation

/// Headlines may wrap between words but never inside one: at large font scales (or with a long
/// app name on the lock screen) the size steps down until the longest word fits `width`.
///
/// The width of a word does not shrink in proportion to its size (Bricolage's optical sizing
/// makes small sizes relatively wider), so a single proportional step is not enough (QA on #127):
/// the size is found by measuring every word, with a binary search between `minFit` of the size
/// and the full size. SwiftUI does not hyphenate, so a line can only end between words.
///
/// `fontScale` is the view's `@Environment(\.keptFontScale)`: the words are measured at the size
/// they will be drawn at.
public func fitLongestWord(text: String, style: KeptTextStyle, width: Double, fontScale: Double = 1) -> KeptTextStyle {
    let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    if words.isEmpty { return style }
    func scaled(_ k: Double) -> KeptTextStyle {
        k == 1 ? style : style.copy(fontSize: style.fontSize * k, lineHeight: style.lineHeight * k)
    }
    func fits(_ k: Double) -> Bool {
        let s = scaled(k)
        return words.allSatisfy { s.width(text: $0, fontScale: fontScale) <= width }
    }
    if fits(1) { return style }
    // The largest scale that fits, searched in [minFit, 1). A word so long that even minFit does
    // not fit keeps shrinking below it: a smaller headline is better than one split mid-word.
    var lo = fits(minFit) ? minFit : 0.05
    var hi = lo == minFit ? 1 : minFit
    for _ in 0..<12 {
        let mid = (lo + hi) / 2
        if fits(mid) { lo = mid } else { hi = mid }
    }
    return scaled(lo)
}

/// The smallest fraction of the size a headline is taken down to.
public let minFit = 0.35
