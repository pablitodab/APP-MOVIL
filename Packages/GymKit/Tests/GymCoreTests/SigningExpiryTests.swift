import XCTest
@testable import GymCore

final class SigningExpiryTests: XCTestCase {
    private var madrid: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return calendar
    }()

    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private let expiration = ISO8601DateFormatter().date(from: "2026-12-18T17:30:00Z")!

    func testValidWhenMoreThanTwoDaysLeft() {
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: date("2026-12-11T17:30:00Z")), .valid)
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: date("2026-12-16T17:29:59Z")), .valid)
    }

    func testExpiringSoonFromTwoDaysBefore() {
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: date("2026-12-16T17:30:00Z")), .expiringSoon)
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: date("2026-12-18T17:29:59Z")), .expiringSoon)
    }

    func testExpiredAtAndAfterExpiration() {
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: expiration), .expired)
        XCTAssertEqual(SigningExpiry.status(expiration: expiration, now: date("2027-01-01T00:00:00Z")), .expired)
    }

    func testReminderIsDayBeforeAtTenLocal() {
        // Caduca el 18 a las 18:30 en Madrid → aviso el 17 a las 10:00 de Madrid (09:00 UTC).
        let reminder = SigningExpiry.reminderDate(expiration: expiration, now: date("2026-12-11T17:30:00Z"), calendar: madrid)
        XCTAssertEqual(reminder, date("2026-12-17T09:00:00Z"))
    }

    func testReminderUsesLocalDayNotUTCDay() {
        // 23:30 UTC del 17 ya es el 18 en Madrid (00:30): el día antes local es el 17.
        let lateExpiration = date("2026-12-17T23:30:00Z")
        let reminder = SigningExpiry.reminderDate(expiration: lateExpiration, now: date("2026-12-11T00:00:00Z"), calendar: madrid)
        XCTAssertEqual(reminder, date("2026-12-17T09:00:00Z"))
    }

    func testNoReminderWhenItWouldBeInThePast() {
        XCTAssertNil(SigningExpiry.reminderDate(expiration: expiration, now: date("2026-12-17T09:00:00Z"), calendar: madrid))
        XCTAssertNil(SigningExpiry.reminderDate(expiration: expiration, now: date("2026-12-19T00:00:00Z"), calendar: madrid))
    }
}
