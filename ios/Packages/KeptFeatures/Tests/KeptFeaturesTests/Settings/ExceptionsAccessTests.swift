import KeptData
import Testing
@testable import KeptFeatures

/// "Choose apps" opens Apple's picker only with Screen Time access, asking for it first: without
/// it the picker hands back nothing and the picks are lost. Onboarding shows this page a step
/// before the permissions page, so the first tap there is usually without access.
struct ExceptionsAccessTests {
    @Test func withAccessThePickerOpensWithoutAsking() async {
        let perms = SettingsFakePermissions(granted: [.screenTime])
        #expect(await ExceptionsBody.screenTimeReady(perms))
        #expect(perms.requests.isEmpty)
    }

    @Test func withoutAccessItAsksAndOpensOnceGranted() async {
        let perms = SettingsFakePermissions(grantsOnRequest: true)
        #expect(await ExceptionsBody.screenTimeReady(perms))
        #expect(perms.requests == [.screenTime])
    }

    @Test func refusedAccessKeepsThePickerShut() async {
        let perms = SettingsFakePermissions(grantsOnRequest: false)
        #expect(await ExceptionsBody.screenTimeReady(perms) == false)
        #expect(perms.requests == [.screenTime])
    }
}
