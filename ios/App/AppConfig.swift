import Foundation

/// Keys that come from the repo's `.env`, by way of Secrets.xcconfig and the `KeptConfig` dictionary
/// in Info.plist. A blank key reads as nil: analytics goes quiet and sign-in shows an error, as on
/// Android.
struct AppConfig: Equatable, Sendable {
    var postHogProjectToken: String?
    var postHogHost: String?
    var supabaseURL: URL?
    var supabasePublishableKey: String?
    var googleIOSClientID: String?

    init(infoDictionary: [String: Any]) {
        let values = infoDictionary["KeptConfig"] as? [String: Any] ?? [:]
        func string(_ key: String) -> String? {
            guard let value = (values[key] as? String)?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
            return value
        }
        postHogProjectToken = string("PostHogProjectToken")
        postHogHost = string("PostHogHost")
        supabaseURL = string("SupabaseURL").flatMap(URL.init(string:))
        supabasePublishableKey = string("SupabasePublishableKey")
        googleIOSClientID = string("GoogleIOSClientID")
    }

    static let current = AppConfig(infoDictionary: Bundle.main.infoDictionary ?? [:])
}
