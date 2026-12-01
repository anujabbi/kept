// Port of the Android app's `core/domain/PetalShower.kt`.

/// Petals that fall once (the `.petal` / `petalFall` keyframes of `A5-Recap`, `A16-Celebrate` and
/// `A17-Evolve`), as functions of the milliseconds since the moment started, so a view only reads a
/// clock. The recap and the two moments use the same shape and colours and differ in count, spread,
/// timing and how far the petals fall; each file's script is one `of` call.
///
/// A petal is `wDp` × `hDp`, starts at `topDp`, falls `fallDp` and turns `turnDeg` over `durationMs`
/// after its own delay. Its opacity is linear between the keyframes 0% (0), 10% (1), `fadeOutFrom`
/// (1) and 100% (0).
public struct PetalShower: Equatable, Sendable {
    public struct Petal: Equatable, Sendable {
        public let xDp: Double
        /// ARGB, 0xAARRGGBB.
        public let colour: UInt32
        public let delayMs: Int

        public init(xDp: Double, colour: UInt32, delayMs: Int) {
            self.xDp = xDp
            self.colour = colour
            self.delayMs = delayMs
        }
    }

    public let petals: [Petal]
    public let durationMs: Int
    public let fallDp: Double
    public let turnDeg: Double
    public let fadeOutFrom: Double

    public init(petals: [Petal], durationMs: Int, fallDp: Double, turnDeg: Double, fadeOutFrom: Double) {
        self.petals = petals
        self.durationMs = durationMs
        self.fallDp = fallDp
        self.turnDeg = turnDeg
        self.fadeOutFrom = fadeOutFrom
    }

    /// When the last petal has fallen.
    public var endMs: Int { (petals.map(\.delayMs).max() ?? 0) + durationMs }

    /// A petal's progress through its own fall, 0 to 1, or nil before it starts or after it ends.
    public func progress(p: Petal, ms: Int) -> Double? {
        let t = Double(ms - p.delayMs) / Double(durationMs)
        return t < 0 || t > 1 ? nil : t
    }

    /// `petalFall` opacity at progress `t`: 0 → 1 over the first 10%, 1 until `fadeOutFrom`, then back to 0.
    public func alpha(_ t: Double) -> Double {
        if t <= Self.fadeInTo { return t / Self.fadeInTo }
        if t <= fadeOutFrom { return 1 }
        return max((1 - t) / (1 - fadeOutFrom), 0)
    }

    public static let topDp = -24.0
    public static let wDp = 10.0
    public static let hDp = 16.0
    public static let fadeInTo = 0.1

    /// `#FF8FB0 #FFFFFF #8B7CF6 #2FA866 #FFF4C2`, as ARGB; petal `i` takes colour `i % 5`.
    public static let colours: [UInt32] = [0xFFFF_8FB0, 0xFFFF_FFFF, 0xFF8B_7CF6, 0xFF2F_A866, 0xFFFF_F4C2]

    /// The design scripts' loop: petal `i` sits at `x0 + (i × xStep) % xMod` and starts after
    /// `((i × delayStep) % delayMod) / 10` seconds.
    public static func of(
        count: Int, x0: Int, xStep: Int, xMod: Int, delayStep: Int, delayMod: Int,
        durationMs: Int, fallDp: Double, turnDeg: Double, fadeOutFrom: Double
    ) -> PetalShower {
        PetalShower(
            petals: (0..<count).map { i in
                Petal(xDp: Double(x0 + (i * xStep) % xMod), colour: colours[i % colours.count], delayMs: ((i * delayStep) % delayMod) * 100)
            },
            durationMs: durationMs, fallDp: fallDp, turnDeg: turnDeg, fadeOutFrom: fadeOutFrom
        )
    }
}
