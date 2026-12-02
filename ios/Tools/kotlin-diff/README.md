# Kotlin ↔ Swift differential harness

Used once, on 2026-12-01, to check the `KeptCore` port against the Android domain code it was
ported from. It compiles the unmodified Kotlin in `app/src/main/java/com/example/kept/core/domain`
on a desktop JVM, calls every public member over grids of inputs, and prints one line per call. A
Swift executable makes the same calls against `KeptCore`, and `compare.py` diffs the two outputs
(strings are compared with every non-ASCII character escaped, so copy is checked code point by
code point).

Result of that run: about 1.28 million calls compared. The only differences left were a half-emoji
cut in `PromiseDraft.withActivity` (Swift keeps whole characters, on purpose) and letters whose case
pairs are newer than the JDK's Unicode tables.

It is kept as a record and a starting point, not as a maintained tool:

- `build_kt.sh` reads three files that are not committed because they hold machine paths:
  `kotlinc.cp` (the Kotlin compiler's classpath), `stdlib.path` and `reflect.path` (the Kotlin
  standard library and reflection jars). All three can be found in the Gradle cache after an Android
  build (`~/.gradle/caches`).
- `gen.py` writes `swift/Sources/DiffHarness/Generated.swift` from the reflected Kotlin API using
  the naming rules in `docs/ios/PORTING.md`; `kt/Manual.kt` and `Manual.swift` are the hand-written
  sweeps.
- Run the Kotlin side, then `swift run` in `swift/`, then `compare.py` on the two outputs.
