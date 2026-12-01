// No Kotlin test behind this one: on Android the route is a string extra read in MainActivity.

import Foundation
import Testing
@testable import KeptNotify

struct NotificationRouteTests {
    @Test func theValuesTheExtensionsAndTheAppAgreeOn() {
        #expect(NotificationRoute.userInfoKey == "route")
        #expect(KeptNotifications.extraRoute == "route")
        #expect(NotificationRoute.allCases.map(\.value) == ["home", "recap", "settings", "locked"])
        #expect(NotificationRoute.urlScheme == "kept")
    }

    @Test func aRouteIsReadFromANotificationsUserInfo() {
        for route in NotificationRoute.allCases {
            #expect(NotificationRoute.parse([NotificationRoute.userInfoKey: route.value]) == route)
        }
        // As the system hands it over, with whatever else rides along.
        let userInfo: [AnyHashable: Any] = ["route": "locked", "reminder_kind": "morning", 7: 7]
        #expect(NotificationRoute.parse(userInfo) == .locked)
        #expect(NotificationRoute.parse([:]) == nil)
        #expect(NotificationRoute.parse(["route": "nowhere"]) == nil)
        #expect(NotificationRoute.parse(["route": 3]) == nil)
        #expect(NotificationRoute.parse(["Route": "home"]) == nil)
    }

    @Test func aRouteIsReadFromAKeptLink() throws {
        for route in NotificationRoute.allCases {
            let url = try #require(route.url)
            #expect(url.absoluteString == "kept://\(route.value)")
            #expect(NotificationRoute.parse(url: url) == route)
        }
        #expect(NotificationRoute.parse(url: try #require(URL(string: "KEPT://locked"))) == .locked)
        #expect(NotificationRoute.parse(url: try #require(URL(string: "kept://locked?from=shield"))) == .locked)
        #expect(NotificationRoute.parse(url: try #require(URL(string: "kept://nowhere"))) == nil)
        #expect(NotificationRoute.parse(url: try #require(URL(string: "https://locked"))) == nil)
        #expect(NotificationRoute.parse(url: try #require(URL(string: "kept:locked"))) == nil)
    }
}
