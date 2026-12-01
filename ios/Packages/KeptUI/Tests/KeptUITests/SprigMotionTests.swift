import KeptCore
import Testing
@testable import KeptUI

/// The frame rules ported from `SprigA.dc.html`, without a frame clock.
struct SprigMotionTests {
    private func run(_ m: SprigMotion, _ seconds: Double, dt: Double = 1.0 / 60) {
        var left = seconds
        while left > 0 {
            m.step(min(dt, left))
            left -= dt
        }
    }

    private func frame(_ m: SprigMotion, _ pose: SprigPose = .idle, tear: Bool = false) -> SprigFrame {
        SprigFrame.of(pose: pose, stage: 3, outfit: .none, tear: tear, s: m)
    }

    @Test func tapHopsWithJoyAndDecaysInAboutSixTenths() {
        let m = SprigMotion { 0.5 }
        m.press(1_000)
        #expect(m.hop == 1)
        run(m, 0.1)
        let f = frame(m)
        #expect(f.bodyDy < 0, "rises")
        #expect(f.eyeJoy, "joy eyes")
        #expect(f.armL > 30, "arms up")
        run(m, 0.55)
        #expect(m.hop == 0)
    }

    @Test func threeTapsWithin450msTickle() {
        let m = SprigMotion()
        m.press(0)
        m.release()
        m.press(300)
        m.release()
        #expect(m.tick == 0)
        m.press(600)
        #expect(m.tick == 1)
    }

    @Test func slowTapsDoNotTickle() {
        let m = SprigMotion()
        m.press(0)
        m.press(500)
        m.press(1_000)
        #expect(m.tick == 0)
    }

    @Test func dragOver20pxPetsAndStopsTheTear() {
        let m = SprigMotion()
        run(m, 0.5)  // tear phase visible
        #expect(frame(m, .droop, tear: true).tearAlpha > 0)
        m.press(0)
        m.move(fx: 0.5, fy: 0.5, dragPx: 12)
        #expect(!m.petting)
        m.move(fx: 0.55, fy: 0.5, dragPx: 12)
        #expect(m.petting)
        run(m, 0.5)
        let f = frame(m, .droop, tear: true)
        #expect(f.eyeJoy, "joy eyes")
        #expect(f.blush > 0.9, "stronger blush")
        #expect(f.tearAlpha == 0, "no tear")
        #expect(!f.brows, "not sad")
    }

    @Test func twelveSecondsUntouchedIdleSleepsAndATouchWakes() {
        let m = SprigMotion()
        run(m, 11.9)
        #expect(!frame(m).zzz)
        run(m, 0.2)
        #expect(frame(m).zzz)
        #expect(frame(m).eyeShut)
        // Only idle falls asleep.
        #expect(!frame(m, .cheer).zzz)
        m.press(0)
        #expect(!frame(m).zzz)
    }

    @Test func blinksEvery2To5AndAHalfSecondsFor130ms() {
        var blinks: [Double] = []
        for r in [0.0, 1.0] {
            let m = SprigMotion { r }
            var t = 0.0
            var was = false
            var starts: [Double] = []
            while t < 12 {
                m.step(0.01)
                t += 0.01
                if m.blink > 0, !was { starts.append(t) }
                was = m.blink > 0
            }
            blinks += zip(starts, starts.dropFirst()).map { $1 - $0 }
            #expect(abs(starts[0] - 2.5) <= 0.02, "first blink at 2.5s")
        }
        #expect(abs(blinks[0] - 2) <= 0.05)
        #expect(abs(blinks[blinks.count - 1] - 5.5) <= 0.05)
    }

    @Test func droopWithTearShowsSadBrowsAndAFallingTear() {
        let m = SprigMotion()
        run(m, 0.5)
        let f = frame(m, .droop, tear: true)
        #expect(f.brows)
        #expect(f.mouthFrown)
        #expect(f.tearAlpha > 0)
        #expect(frame(m, .droop, tear: false).tearAlpha == 0)
    }

    @Test func reduceMotionFreezesSwayHopAndWobbleButStillBlinks() {
        let m = SprigMotion { 0 }
        m.still = true
        let before = frame(m)
        m.press(0)
        m.press(100)
        m.press(200)
        run(m, 3)
        let after = frame(m)
        #expect(m.t == 0)
        #expect(m.hop == 0)
        #expect(m.tick == 0)
        #expect(before.armL == after.armL)
        #expect(before.bodyDy == after.bodyDy)
        #expect(before.lean == after.lean)
        #expect(m.nextBlink < 2.5, "blinked")
    }

    @Test func posesMatchTheReference() {
        let m = SprigMotion()
        let cheer = frame(m, .cheer)
        #expect(cheer.eyeJoy && cheer.mouthOpen)
        #expect(abs(cheer.armL - 150) <= 0.01)
        #expect(abs(cheer.armR - -150) <= 0.01)
        let guarding = frame(m, .guard)
        #expect(guarding.mouthFlat && guarding.eyeOpen)
        #expect(guarding.armL == 8)
        #expect(abs(guarding.armR - -138) <= 0.01)
        let wave = frame(m, .wave)
        #expect(wave.mouthSmile)
        #expect(abs(wave.armR - -140) <= 0.01)
        let droop = frame(m, .droop)
        #expect(droop.mouthFrown && droop.brows)
        #expect(abs(droop.sprout - 32) <= 0.01)
        #expect(abs(droop.bodyDy - 4) <= 0.01)
        let sleep = frame(m, .sleep)
        #expect(sleep.eyeShut && sleep.zzz)
        #expect(abs(sleep.sprout - 18) <= 0.01)
        let idle = frame(m, .idle)
        #expect(idle.eyeOpen && idle.mouthSmile && !idle.zzz)
    }

    @Test func followEasesTowardTheFinger() {
        let m = SprigMotion()
        m.move(fx: 1, fy: 0.55, dragPx: 0)
        #expect(m.tx == 1)
        m.step(1.0 / 60)
        #expect(abs(m.lx - 0.15) <= 0.01)  // ease min(1, dt * 9)
        run(m, 1)
        #expect(abs(m.lx - 1) <= 0.01)
        #expect(frame(m).eyesDx > 3)
        m.release()
        #expect(m.tx == 0)
    }
}
