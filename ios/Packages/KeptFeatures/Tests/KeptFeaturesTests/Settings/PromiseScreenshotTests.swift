import Testing
@testable import KeptFeatures

/// The promise (#218) at 412 × 915, font scale 1.0 and 2.0: Exercise 4 days a week, Read every day, each
/// list open, the weekly choices off at three goals, "Something else…", a photo habit, the last
/// habit, and Sprig's cheer. Each is drawn and laid beside the golden
/// `app/src/test/screenshots/promise_*`. Also checks every state fits (`PromiseShots.everyStateFits`).
@MainActor
struct PromiseScreenshotTests {
    private let shots = PromiseShots.wide

    @Test func exercise() throws { try shots.shot("exercise", 1) }
    @Test func exerciseFont2() throws { try shots.shot("exercise", 2) }
    @Test func readDaily() throws { try shots.shot("read_daily", 1) }
    @Test func readDailyFont2() throws { try shots.shot("read_daily", 2) }
    @Test func activityList() throws { try shots.shot("activity_list", 1) }
    @Test func daysList() throws { try shots.shot("days_list", 1) }
    @Test func daysListFont2() throws { try shots.shot("days_list", 2) }
    @Test func unitList() throws { try shots.shot("unit_list", 1) }
    @Test func limit() throws { try shots.shot("limit", 1) }
    @Test func limitFont2() throws { try shots.shot("limit", 2) }
    @Test func custom() throws { try shots.shot("custom", 1) }
    @Test func customFont2() throws { try shots.shot("custom", 2) }
    @Test func typing() throws { try shots.shot("typing", 1) }
    @Test func photo() throws { try shots.shot("photo", 1) }
    @Test func editLast() throws { try shots.shot("edit_last", 1) }
    @Test func editLastFont2() throws { try shots.shot("edit_last", 2) }
    @Test func cheer() throws { try shots.shot("cheer", 1) }

    @Test func everyStateFits() { shots.everyStateFits() }
}
