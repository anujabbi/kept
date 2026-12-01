// Port of core/data/DayRepository.kt.

internal import GRDB
import KeptCore

public struct DayRepository: Sendable {
    private let database: KeptDatabase
    private let time: TimeSource

    public init(dayDao: DayRecordDao, time: TimeSource) {
        database = dayDao.database
        self.time = time
    }

    public func observeToday() -> AsyncStream<DayRecordEntity?> {
        time.observeToday().flatMapLatest { date in
            database.observe { try DayRecordDao.get($0, date.description) }
        }.removeDuplicates()
    }

    public func observe(_ date: LocalDate) -> AsyncStream<DayRecordEntity?> {
        database.observe { try DayRecordDao.get($0, date.description) }
    }

    public func get(_ date: LocalDate) async throws -> DayRecordEntity? {
        try await database.read { try DayRecordDao.get($0, date.description) }
    }

    public func ensureToday(_ habitsTotal: Int) async throws {
        try await database.write { try DayRecordDao.insertIfAbsent($0, DayRecordEntity(date: time.todayKey(), habitsTotal: habitsTotal)) }
    }

    public func observeHistory(_ limit: Int = 60) -> AsyncStream<[DayRecordEntity]> {
        database.observe { try DayRecordDao.history($0, limit) }
    }

    /// Last seven days ending today (inclusive), oldest first; missing days are nil.
    public func observeLastSeven() -> AsyncStream<[(LocalDate, DayRecordEntity?)]> {
        time.observeToday().flatMapLatest { today in
            let from = today.minusDays(6)
            return database.observe { try DayRecordDao.between($0, from: from.description, to: today.description) }
                .mapLatest { records in LastSeven(from: from, records: records) }
        }.removeDuplicates().mapLatest { week in
            var byDate: [String: DayRecordEntity] = [:]
            for record in week.records { byDate[record.date] = record }
            return (0...6).map { i in
                let d = week.from.plusDays(i)
                return (d, byDate[d.description])
            }
        }
    }

    /// The week's first day and its records: what `observeLastSeven` compares to tell a change.
    private struct LastSeven: Equatable, Sendable {
        var from: LocalDate
        var records: [DayRecordEntity]
    }
}
