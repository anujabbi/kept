import Foundation
import Testing
@testable import KeptData

struct AppGroupTests {
    /// The group id is spelled out in each entitlements file as well as in `AppGroup.id`. A target
    /// signed for a different group would silently get its own empty container.
    @Test(arguments: ["App", "Extension"])
    func entitlementsNameTheSameGroup(file: String) throws {
        let ios = URL(fileURLWithPath: #filePath)  // ios/Packages/KeptData/Tests/KeptDataTests/…
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = ios.appendingPathComponent("Entitlements/\(file).entitlements")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let groups = (plist as? [String: Any])?["com.apple.security.application-groups"] as? [String]
        #expect(groups == [AppGroup.id])
    }
}
