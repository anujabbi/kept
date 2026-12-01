// The slice of core/analytics/Analytics.kt the data layer reports through.

/// A property value: a `Bool`, an `Int` or a `String`, which is all the data layer ever sends.
public enum DataAnalyticsValue: Equatable, Sendable {
    case bool(Bool)
    case int(Int)
    case string(String)
}

/// Where `HabitActions` and `RolloverRunner` report their events (issue #10). On Android both take
/// the app's `Analytics`; here the data layer has no dependency on the analytics package, so it
/// asks for the one call it makes and the app hands it an adapter over `Analytics.capture`.
///
/// No event sent through here carries a habit title, a goal name or anything that says which app.
public protocol DataAnalytics: Sendable {
    func capture(event: String, properties: [String: DataAnalyticsValue])
}

extension DataAnalytics {
    public func capture(event: String) {
        capture(event: event, properties: [:])
    }
}

/// Reports nothing: for tests, previews, and a process that has no analytics (an extension).
public struct NoDataAnalytics: DataAnalytics {
    public init() {}
    public func capture(event: String, properties: [String: DataAnalyticsValue]) {}
}
