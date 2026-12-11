import XCTest
@testable import GymCore

final class StatsPeriodTests: XCTestCase {
    private let calendar = GymCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour)))
    }

    // Jueves 13-11-2025 a las 10:00.
    private func now() throws -> Date { try date(2025, 11, 13, hour: 10) }

    func testCurrentWeekIsMondayToSundayByDay() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: try now(), calendar: calendar))
        XCTAssertEqual(period.interval.start, try date(2025, 11, 10))
        XCTAssertEqual(period.interval.end, try date(2025, 11, 17))
        XCTAssertEqual(period.buckets.count, 7)
        XCTAssertEqual(period.buckets.first?.start, try date(2025, 11, 10))
        XCTAssertTrue(period.isCurrent)
    }

    func testPreviousWeek() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .week, offset: -1, now: try now(), calendar: calendar))
        XCTAssertEqual(period.interval.start, try date(2025, 11, 3))
        XCTAssertEqual(period.interval.end, try date(2025, 11, 10))
    }

    func testMonthHasOneBucketPerDay() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .month, now: try now(), calendar: calendar))
        XCTAssertEqual(period.interval.start, try date(2025, 11, 1))
        XCTAssertEqual(period.interval.end, try date(2025, 12, 1))
        XCTAssertEqual(period.buckets.count, 30)

        let february = try XCTUnwrap(StatsPeriod(range: .month, offset: -9, now: try now(), calendar: calendar))
        XCTAssertEqual(february.interval.start, try date(2025, 2, 1))
        XCTAssertEqual(february.buckets.count, 28)
    }

    func testYearIsCalendarYearByMonth() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .year, now: try now(), calendar: calendar))
        XCTAssertEqual(period.buckets.count, 12)
        XCTAssertEqual(period.interval.start, try date(2025, 1, 1))
        XCTAssertEqual(period.interval.end, try date(2026, 1, 1))

        let previous = try XCTUnwrap(period.previous(now: try now(), calendar: calendar))
        XCTAssertEqual(previous.interval.start, try date(2024, 1, 1))
        XCTAssertEqual(previous.offset, -1)
    }

    func testCurrentWeekComparesWithSameDaysOfPreviousWeek() throws {
        // Jueves: lunes a jueves frente a lunes a jueves de la semana pasada.
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: try now(), calendar: calendar))
        let previous = try XCTUnwrap(period.previous(now: try now(), calendar: calendar))
        let interval = try XCTUnwrap(period.comparableInterval(of: previous, now: try now(), calendar: calendar))
        XCTAssertEqual(interval.start, try date(2025, 11, 3))
        XCTAssertEqual(interval.end, try date(2025, 11, 7))
    }

    func testPastPeriodComparesWithWholePreviousPeriod() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .month, offset: -1, now: try now(), calendar: calendar))
        let previous = try XCTUnwrap(period.previous(now: try now(), calendar: calendar))
        let interval = try XCTUnwrap(period.comparableInterval(of: previous, now: try now(), calendar: calendar))
        XCTAssertEqual(interval, previous.interval) // septiembre entero
        XCTAssertEqual(interval.start, try date(2025, 9, 1))
    }

    func testComparableIntervalNeverPassesPreviousPeriod() throws {
        // 31 de marzo: el tramo de febrero se corta en su último día.
        let march31 = try date(2025, 3, 31, hour: 9)
        let period = try XCTUnwrap(StatsPeriod(range: .month, now: march31, calendar: calendar))
        let previous = try XCTUnwrap(period.previous(now: march31, calendar: calendar))
        let interval = try XCTUnwrap(period.comparableInterval(of: previous, now: march31, calendar: calendar))
        XCTAssertEqual(interval.end, try date(2025, 3, 1))
    }

    func testElapsedIntervalStopsAtEndOfToday() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: try now(), calendar: calendar))
        let elapsed = try XCTUnwrap(period.elapsedInterval(now: try now(), calendar: calendar))
        XCTAssertEqual(elapsed.start, try date(2025, 11, 10))
        XCTAssertEqual(elapsed.end, try date(2025, 11, 14))
        XCTAssertEqual(period.elapsedDayCount(now: try now(), calendar: calendar), 4)

        let past = try XCTUnwrap(StatsPeriod(range: .week, offset: -1, now: try now(), calendar: calendar))
        XCTAssertEqual(past.elapsedDayCount(now: try now(), calendar: calendar), 7)
    }

    func testBucketIndexIsHalfOpen() throws {
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: try now(), calendar: calendar))
        XCTAssertEqual(period.bucketIndex(for: try date(2025, 11, 10)), 0)
        XCTAssertEqual(period.bucketIndex(for: try date(2025, 11, 16, hour: 23)), 6)
        XCTAssertNil(period.bucketIndex(for: try date(2025, 11, 17)))
        XCTAssertNil(period.bucketIndex(for: try date(2025, 11, 9, hour: 23)))
    }
}

final class PeriodStatsTests: XCTestCase {
    private let calendar = GymCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour)))
    }

    func testHealthTotalsAndDailyAverageUseElapsedDays() throws {
        let now = try date(2025, 11, 13, hour: 10) // jueves: 4 días transcurridos
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: now, calendar: calendar))
        let summaries = [
            HealthDaySummary(day: try date(2025, 11, 10), steps: 8000, walkingRunningDistanceMeters: 6000, exerciseMinutes: 30, activeEnergyKcal: 400, basalEnergyKcal: 1700),
            HealthDaySummary(day: try date(2025, 11, 12), steps: 4000, walkingRunningDistanceMeters: 2000, exerciseMinutes: 10, activeEnergyKcal: 200, basalEnergyKcal: 1700),
            HealthDaySummary(day: try date(2025, 11, 9), steps: 99_999), // fuera del periodo
        ]
        let stats = HealthPeriodStats(period: period, summaries: summaries, now: now, calendar: calendar)

        XCTAssertEqual(stats.totals.steps, 12_000)
        XCTAssertEqual(stats.totals.walkingRunningDistanceMeters, 8000)
        XCTAssertEqual(stats.totals.basalEnergyKcal, 3400)
        XCTAssertEqual(stats.elapsedDays, 4)
        XCTAssertEqual(stats.dailyAverage?.steps, 3000)
        XCTAssertEqual(stats.dailyAverage?.value(of: .activeEnergy), 150)
        XCTAssertEqual(stats.buckets.count, 7)
        XCTAssertEqual(stats.buckets[0].totals.steps, 8000)
        XCTAssertEqual(stats.buckets[1].totals, .zero)
        XCTAssertEqual(stats.buckets[2].totals.exerciseMinutes, 10)
    }

    func testHealthYearGroupsByMonth() throws {
        let now = try date(2025, 11, 13, hour: 10)
        let period = try XCTUnwrap(StatsPeriod(range: .year, now: now, calendar: calendar))
        let summaries = [
            HealthDaySummary(day: try date(2025, 10, 1), steps: 1000),
            HealthDaySummary(day: try date(2025, 10, 31), steps: 2000),
            HealthDaySummary(day: try date(2025, 11, 1), steps: 500),
        ]
        let stats = HealthPeriodStats(period: period, summaries: summaries, now: now, calendar: calendar)
        XCTAssertEqual(stats.buckets[9].totals.steps, 3000) // octubre
        XCTAssertEqual(stats.buckets[10].totals.steps, 500) // noviembre
    }

    func testTrainingTimeGroupsByStartDay() throws {
        let now = try date(2025, 11, 13, hour: 22)
        let period = try XCTUnwrap(StatsPeriod(range: .week, now: now, calendar: calendar))
        let workouts = [
            WorkoutSpan(start: try date(2025, 11, 10, hour: 18), end: try date(2025, 11, 10, hour: 19), estimatedActiveKcal: 300),
            WorkoutSpan(start: try date(2025, 11, 10, hour: 7), end: try date(2025, 11, 10, hour: 7).addingTimeInterval(1800)),
            // Empieza el miércoles antes de medianoche: cuenta para el miércoles.
            WorkoutSpan(start: try date(2025, 11, 12, hour: 23), end: try date(2025, 11, 13, hour: 0).addingTimeInterval(1800), estimatedActiveKcal: 200),
            WorkoutSpan(start: try date(2025, 11, 3, hour: 18), end: try date(2025, 11, 3, hour: 19)), // semana anterior
        ]
        let stats = TrainingPeriodStats(period: period, workouts: workouts, calendar: calendar)

        XCTAssertEqual(stats.workoutCount, 3)
        XCTAssertEqual(stats.trainingDayCount, 2)
        XCTAssertEqual(stats.totalSeconds, 3600 + 1800 + 5400)
        XCTAssertEqual(stats.estimatedActiveKcal, 500)
        XCTAssertEqual(stats.buckets[0].seconds, 5400)
        XCTAssertEqual(stats.buckets[0].workoutCount, 2)
        XCTAssertEqual(stats.buckets[2].seconds, 5400)
        XCTAssertEqual(stats.buckets[3].seconds, 0)
    }

    func testNegativeDurationCountsAsZero() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(WorkoutSpan(start: start, end: start.addingTimeInterval(-60)).duration, 0)
    }
}

final class PeriodChangeTests: XCTestCase {
    private let calendar = GymCalendar.make(timeZone: TimeZone(identifier: "UTC")!)

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour)))
    }

    func testRelativeChange() {
        let change = PeriodChange(current: 112, previous: 100)
        XCTAssertEqual(change.difference, 12)
        XCTAssertEqual(change.relative ?? 0, 0.12, accuracy: 1e-9)
        XCTAssertEqual(change.direction, .up)
        XCTAssertEqual(PeriodChange(current: 3, previous: 5).direction, .down)
        XCTAssertEqual(PeriodChange(current: 2, previous: 2).direction, .same)
    }

    func testNoPercentageWithoutPreviousValue() {
        let change = PeriodChange(current: 4, previous: 0)
        XCTAssertNil(change.relative)
        XCTAssertEqual(change.difference, 4)
    }

    func testHealthSumUsesHalfOpenInterval() throws {
        let summaries = [
            HealthDaySummary(day: try date(2025, 11, 3), steps: 1000),
            HealthDaySummary(day: try date(2025, 11, 6), steps: 2000),
            HealthDaySummary(day: try date(2025, 11, 7), steps: 4000),
        ]
        let interval = DateInterval(start: try date(2025, 11, 3), end: try date(2025, 11, 7))
        XCTAssertEqual(HealthTotals.sum(summaries, in: interval).steps, 3000)
    }

    func testTrainingTotalsCountWorkoutsByStart() throws {
        let workouts = [
            WorkoutSpan(start: try date(2025, 11, 3, hour: 18), end: try date(2025, 11, 3, hour: 19)),
            WorkoutSpan(start: try date(2025, 11, 6, hour: 23), end: try date(2025, 11, 7, hour: 0).addingTimeInterval(1800)),
            WorkoutSpan(start: try date(2025, 11, 7, hour: 9), end: try date(2025, 11, 7, hour: 10)),
        ]
        let interval = DateInterval(start: try date(2025, 11, 3), end: try date(2025, 11, 7))
        let totals = TrainingTotals(workouts: workouts, in: interval)
        XCTAssertEqual(totals.workoutCount, 2)
        XCTAssertEqual(totals.totalSeconds, 3600 + 5400)
    }
}
