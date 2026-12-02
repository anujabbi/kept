# Porting conventions: Kotlin → Swift

Everyone porting a piece of the Android app follows these, so pieces written apart fit together
without anyone having seen the other's code. A caller can work out a Swift signature from the
Kotlin one alone. If a rule here cannot be followed, say so in your report; do not quietly pick
another.

The Android source is under `app/src/main/java/com/example/kept/`. The Kotlin code is the truth.
The copy is final: lift every string character for character, including non-breaking spaces
(` `), curly quotes and the `…` character.

## Names

| Kotlin | Swift |
|---|---|
| `object Foo` | `public enum Foo` with `static` members (a namespace; no cases) |
| `data class Foo(...)` | `public struct Foo: Equatable, Sendable` (add `Hashable` if used as a key), with an explicit `public init` that keeps Kotlin's parameter order and defaults |
| `class Foo(...)` holding only values | the same `struct` |
| `enum class Foo { BAR_BAZ }` | `public enum Foo: CaseIterable, Sendable { case barBaz }`. `entries` → `allCases`. An enum's constructor properties become computed properties. A case that is a Swift keyword is written in backticks at its declaration (`` case `guard` ``) and used plainly (`.guard`) |
| `sealed class` / `sealed interface` | `enum` with associated values |
| `const val FOO_BAR` / top-level or object `val FOO_BAR` | `public static let fooBar` |
| `fun fooBar(...)`, `val fooBar` | the same name |
| nested types | nested the same way |
| `Type?` | `Type?` |
| `List<T>` / `Set<T>` / `Map<K, V>` | `[T]` / `Set<T>` / `[K: V]` |
| `Pair<A, B>` | a tuple, or a small struct if it is stored |
| extension function `fun Int.foo()` | `extension Int { public func foo() }` |

Type names never change. Every ported declaration is `public`.

**Parameter labels.** A function with exactly one parameter takes it unlabelled
(`stage(_ form: SprigForm)`). A function with two or more labels every parameter with its Kotlin
name (`dueInKept(pendingDate:shownDate:today:allDoneOnTime:)`). Initialisers always label, with
the Kotlin names. Default values are kept.

**Clashes.** If a constant and a function would get the same Swift name and the compiler objects,
keep the function's name and add a describing suffix to the constant; leave a one-line comment.

## Types

| Kotlin | Swift |
|---|---|
| `Int`, `Long` | `Int` |
| `Float`, `Double`, `Dp` values | `Double` |
| `Boolean` | `Bool` |
| colours held as `Long` ARGB | `UInt32` (`0xAARRGGBB`) |
| `java.time.LocalDate`, `LocalTime`, `LocalDateTime`, `Instant`, `DayOfWeek` | the types of the same name in `KeptCore/Dates.swift`. Read that file first; add to it if a java.time method you need is missing |
| `ZoneId` | `TimeZone` |
| `java.time.Duration` | an `Int` of milliseconds, named with a `Millis` suffix (`Millis.ofMinutes(30)`) |
| `LocalDate.parse(s)` | `LocalDate.parse(s)`, which returns an optional instead of throwing |
| a date used as a key (`date.toString()`) | `date.description` |

Integer division and `%` behave the same in both languages; keep the arithmetic as written.
`roundToInt()` rounds half up for positive numbers: use `Int((x).rounded())` only where the Kotlin
semantics match, and check `.5` cases. `coerceIn`, `coerceAtLeast`, `coerceAtMost` → `min`/`max`.

`require(...)` and `check(...)` → `precondition(...)`. `error("…")` → `fatalError("…")`.
`!!` → a guarded unwrap where one is natural, `!` only where Kotlin would also crash.

String templates → interpolation. `"%d".format(x)` → `String(format:)` or interpolation. Time
labels such as "7:00 am" are built by hand exactly as the Kotlin does, never with a
`DateFormatter` (the copy is English and fixed).

## Code quality

- Swift 6 language mode with strict concurrency. No `@unchecked Sendable`, `nonisolated(unsafe)` or
  `@preconcurrency` unless there is no other way; when used, a comment says why it is safe.
- Carry over the Kotlin doc comments that explain a rule or a decision, reworded only where they
  mention Android or Compose. Start each file with `// Port of core/domain/Foo.kt.` (the path
  relative to the Android source root). Comments describe the code; they do not tell the story of
  the port.
- One Swift file per Kotlin file, with the same base name, unless stated otherwise.
- No force unwraps or `try!` outside tests.
- Zero compiler warnings.

## UI (KeptUI, KeptScreens, the app)

- SwiftUI, iOS 17 minimum. `dp` and `sp` are points, 1:1.
- A `@Composable fun FooBar(...)` becomes `public struct FooBar: View` with a `public init` whose
  parameters keep the Kotlin names and order. `Modifier` parameters are dropped; callers use
  SwiftUI modifiers. Slots (`content: @Composable () -> Unit`) become `@ViewBuilder` closures.
  Callbacks keep their names (`onClick`, `onDone`).
- Colours come from `DaybreakColors`, `Sky` and `LockPalette` in `KeptUI/Tokens.swift`. A hex that
  has a token is never written anywhere else. Other colours: `Color(argb:)` / `Color(rgb:)`.
- Fonts come from `KeptFont` (five cuts, loaded by file; never register them, see
  `DECISIONS-IOS.md`). Text styles come from the type scale in `KeptUI/Theme.swift`.
- Vector art: keep the Android path strings verbatim and turn them into a `Path` with
  `SVGPath.path(_:)`, parsed once into a `static let`.
- `testTag("x")` → `.accessibilityIdentifier("x")`. `contentDescription` / `semantics` →
  `.accessibilityLabel` and the matching traits. Every interactive control is at least 44×44 pt
  to touch (Android uses 48 dp; keep 48 where the layout already allows it).
- Reduce motion: read `@Environment(\.accessibilityReduceMotion)`. Where Android snaps or shows the
  end state, so does iOS.
- The app is light only and portrait only.
- UIKit-only API (haptics, `UIImage`) goes behind `#if canImport(UIKit)` so the packages still build
  and render on macOS, where the tests and the render checks run.
- Animations use the Android durations and easing curves exactly
  (`cubic-bezier(a, b, c, d)` → `Animation.timingCurve(a, b, c, d, duration:)`).

## UI: what the foundation gives you, and its rules

The shared layer in `KeptUI` is finished. Read the source of anything you call; these are the rules
that are easy to get wrong.

- **All displayed text is `KeptText(_:style:color:…)`**, never SwiftUI `Text`. SwiftUI re-flows a
  paragraph so the last line is not one word, which breaks lines differently from Android;
  `KeptText` breaks greedily like Android and spaces lines exactly (including tight leading such as
  52/49.92). Styles are `DaybreakType.*` and `KeptTypography.*` (`KeptTextStyle`; `.copy(...)` to
  vary one). Mixed weights or colours in one paragraph: `AnnotatedString`. A text field or a
  one-line system control uses `.keptTextStyle(_:)`. Headlines that must not break a word:
  `fitLongestWord(text:style:width:fontScale:)`.
- **Scrolling content goes in `KeptScroll { }`**, never a bare `ScrollView`: `ImageRenderer` draws
  nothing inside a `ScrollView`, and `KeptScroll` lays out in place when a render test asks.
- **Corners are circular.** `RoundedRectangle(cornerRadius:style: .circular)` and
  `Capsule(style: .circular)` always; SwiftUI's default is the continuous curve, Android's is not.
- **Reduce motion** is `@Environment(\.localReduceMotion)` (it honours `KeptTheme(reduceMotion:)`,
  which the render tests set). Tweens: `keptTween(reduceMotion:durationMillis:easing:)`, nil means
  snap. Easing: `CubicBezierEasing(a, b, c, d)`.
- **Font scale** is `@Environment(\.keptFontScale)` (1 on a phone today; the `_font2.0` goldens use
  2). Pass it wherever a function takes `fontScale`.
- **Sky and hill:** `SkyScaffold(sky:skyHeight:ground:lightContent:skyContent:content:)`. It fills
  its bounds and never reads the safe area; insets come from `@Environment(\.windowInsets)`
  (`.statusBars`, `.navigationBars`), which the app shell fills. Status-bar colour:
  `.statusBarIcons(light:)`.
- **Icons:** `Icon(DaybreakIcons.Check, contentDescription:tint:)`, sized with `.frame`.
- **Sprig:** `SprigView(form:pose:wilted:tear:silhouetteAlpha:animate:motion:saturation:)`, sized
  with `.frame(width:height:)`. A live Sprig takes its own touches: a parent "tap anywhere" must be
  `.simultaneousGesture(TapGesture())`, not `.onTapGesture`. Petals:
  `Petals(shower:elapsed:)` inside something that redraws each frame.
- **Components** keep their Kotlin names and parameters: `PrimaryButton`, `SecondaryButton`,
  `QuietButton`, `DaybreakHabitRow`, `KeptSwitch`, `KeptChip`, `KeptTabBar`, `RowGroup`,
  `ValueRow`, `SwitchRow`, `StepPage`, `PageHeaderRow`, `StepFooter`, `PromiseCard`,
  `CadenceChip`, `DashedAddRow`, `TimeSlider`, the three banners, `GoogleSignInButton`,
  `View.dashedBorder`, `View.photoTick`. Where Kotlin passes a `Modifier` that carried behaviour,
  the Swift has an explicit parameter (for example `PromiseCardAction`).
- **Render tests:** `Shot.page("name", fontScale:) { view }` renders at Android's 412 × 915 and
  2.625 px per point, so the PNG lines up with the golden of the same name in
  `app/src/test/screenshots/`; `Goldens.golden(_:)` / `Goldens.shot(_:)` load the Android images and
  `GoldenPixels.difference(from:)` compares. Set `KEPT_RENDER_DIR` to choose where PNGs go.

**Helpers in `KeptFeatures/Shared`** (read them before writing your own):
`MeasuringHeights { probes } content: { heights in … }` with `.measuredHeight(id)` for a layout that
depends on the measured height of a text (Android's `onSizeChanged`); `PixelGrid` for Android's
whole-pixel rounding where a layout steps in whole dp; `.testTag(_:)` (identifier plus bounds a test
can read); `Dependencies.shareCard(_:)` and `View.shareSheet(item:)` for sharing;
`String.unbrokenAtHyphens` where Android never breaks after a hyphen.

**Traps found so far:**
- `.accessibilityIdentifier` on a stack is handed down to every element inside it, over their own.
  On a container use `.containerIdentifier(_:)`.
- `.accessibilityHidden(true)` does not keep a `KeptText` out of the accessibility tree; a measuring
  probe must be `.hidden()`.
- `#require` on a value that holds a full page of pixels takes minutes, because Swift Testing
  describes the value. Use a `guard` and `Issue.record`.
- `LockRepository.observeState()` emits only when stored data changes. A screen that depends on
  the clock (the lock window opening, the give-up time passing) also combines `deps.time.ticker(60_000)`.

## Tests

Swift Testing (`import Testing`). One Swift test file per Kotlin test file, named `FooTests.swift`,
holding one `struct FooTests` per Kotlin test class. One `@Test func` per Kotlin `@Test`, named
with the Kotlin name in lowerCamelCase (`` `form thresholds` `` → `formThresholds`). Every
assertion is carried over; none is weakened to make a test pass. A test that cannot be ported
(it tests an Android API) is listed in the report with the reason, not silently dropped.

A regex ported from Kotlin: Swift's `\b` follows Unicode word breaking by default, so `\bcapture` does
not match in `analytics.capture(`. Add `.wordBoundaryKind(.simple)` to get Kotlin's behaviour.

## Working rules for a session porting one piece

- Work only inside the worktree and the folders named in your brief. Never touch
  `/Users/anujabbi/code/kept` (the root checkout) or another session's worktree.
- Commit your work on your worktree's branch as you go, in a few coherent commits. Do not push,
  do not open a PR, do not merge. End every commit message with
  `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`.
- Do not add third-party dependencies unless your brief names them.
- The repo is public: no team ID, device identifier, key or token in any committed file.
- Before you report: the package builds with zero warnings, its tests pass, and you have read your
  own diff once. Report what you built, what you verified and how, what you could not verify, and
  anything in the Kotlin that looked like a bug (port it as it is and flag it; do not fix it).
