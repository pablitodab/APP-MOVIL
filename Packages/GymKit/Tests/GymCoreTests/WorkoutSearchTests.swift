import XCTest
@testable import GymCore

final class WorkoutSearchTests: XCTestCase {
    private let calendar = GymCalendar.make(timeZone: TimeZone(identifier: "Europe/Madrid")!)

    // Viernes 11-12-2026 a las 19:00.
    private func date() throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 19)))
    }

    private func matches(_ query: String, names: [String] = ["Pierna"]) throws -> Bool {
        WorkoutSearch(query: query, calendar: calendar).matches(names: names, date: try date())
    }

    func testFindsByName() throws {
        XCTAssertTrue(try matches("pier"))
        XCTAssertTrue(try matches("press", names: ["Empuje", "Press de banca"]))
        XCTAssertTrue(try matches("EMPUJE", names: ["Empuje"]))
        XCTAssertFalse(try matches("espalda"))
    }

    func testFindsByDateWrittenInSpanish() throws {
        for query in ["11 dic", "11 de diciembre", "diciembre", "Diciembre 2026", "viernes", "11/12", "11/12/2026", "11-12-2026", "11.12.26", "2026", "dic.", "viernes 11"] {
            XCTAssertTrue(try matches(query), query)
        }
    }

    func testDateMatchesFromWordStart() throws {
        XCTAssertFalse(try matches("1 dic"))
        XCTAssertFalse(try matches("1/12"))
        XCTAssertFalse(try matches("12/11"))
        XCTAssertFalse(try matches("jueves"))
        XCTAssertFalse(try matches("noviembre"))
    }

    func testEmptyQueryMatchesEverything() throws {
        XCTAssertTrue(try matches("   "))
    }
}
