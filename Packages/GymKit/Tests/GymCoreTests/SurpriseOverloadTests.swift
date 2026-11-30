import XCTest
@testable import GymCore

/// Generador determinista (SplitMix64) para que los tests del azar sean reproducibles.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class SurpriseOverloadTests: XCTestCase {
    private func set(_ weight: Double, _ reps: Int, _ effort: SetEffort = .normal) -> SetSample {
        SetSample(weightKg: weight, reps: reps, effort: effort)
    }

    func testAddsOneRepToTheWorkingSetWithFewestReps() {
        let latest = [set(60, 10, .warmup), set(80, 8), set(80, 6), set(80, 6)]
        let bump = SurpriseOverload.bump(history: [latest])
        XCTAssertEqual(bump, .addRep(setIndex: 2), "La primera con menos repeticiones, sin contar el calentamiento")
        XCTAssertEqual(bump?.apply(to: latest), [set(60, 10, .warmup), set(80, 8), set(80, 7), set(80, 6)])
    }

    func testAddsWeightAfterTwoSessionsWithTenRepsAtThatWeight() {
        let latest = [set(40, 10, .warmup), set(80, 10), set(80, 10), set(60, 8, .dropset)]
        let before = [set(80, 12), set(80, 10)]
        let bump = SurpriseOverload.bump(history: [latest, before])
        XCTAssertEqual(bump, .addWeight(kg: 2.5))
        // Sube todas las series con peso menos el calentamiento; las repeticiones no cambian.
        XCTAssertEqual(bump?.apply(to: latest), [set(40, 10, .warmup), set(82.5, 10), set(82.5, 10), set(62.5, 8, .dropset)])
    }

    func testOneSessionAtTenRepsIsNotEnoughForWeight() {
        let latest = [set(80, 10), set(80, 10)]
        XCTAssertEqual(SurpriseOverload.bump(history: [latest]), .addRep(setIndex: 0))
        XCTAssertEqual(SurpriseOverload.bump(history: [latest, [set(80, 10), set(80, 9)]]), .addRep(setIndex: 0))
    }

    func testWeightMustBeTheSameInBothSessions() {
        let latest = [set(80, 10), set(80, 10)]
        let lighter = [set(77.5, 12), set(77.5, 10)]
        XCTAssertEqual(SurpriseOverload.bump(history: [latest, lighter]), .addRep(setIndex: 0))
    }

    func testBodyweightOnlyAddsReps() {
        let latest = [set(0, 12), set(0, 10)]
        XCTAssertEqual(SurpriseOverload.bump(history: [latest, latest]), .addRep(setIndex: 1))
        XCTAssertEqual(OverloadBump.addWeight(kg: 2.5).apply(to: latest), latest, "Peso corporal: no se suman kilos")
    }

    func testNothingToBumpWithoutWorkingSetsOrWithTooManyReps() {
        XCTAssertNil(SurpriseOverload.bump(history: []))
        XCTAssertNil(SurpriseOverload.bump(history: [[set(60, 10, .warmup), set(0, 0)]]))
        XCTAssertNil(SurpriseOverload.bump(history: [[set(0, 30), set(0, 35)]]))
    }

    func testApplyIgnoresPositionsThatDoNotExistOrAreWarmups() {
        let samples = [set(60, 10, .warmup), set(80, 8)]
        XCTAssertEqual(OverloadBump.addRep(setIndex: 5).apply(to: samples), samples)
        XCTAssertEqual(OverloadBump.addRep(setIndex: 0).apply(to: samples), samples)
    }

    func testPickChoosesOnlyAmongExercisesWithABumpAndCoversAllOfThem() {
        var generator = SeededGenerator(seed: 42)
        XCTAssertNil(SurpriseOverload.pick(from: [nil, nil], using: &generator))
        let bumps: [OverloadBump?] = [nil, .addRep(setIndex: 0), nil, .addWeight(kg: 2.5), .addRep(setIndex: 1)]
        var chosen = Set<Int>()
        for _ in 0..<200 {
            let pick = SurpriseOverload.pick(from: bumps, using: &generator)
            let index = try! XCTUnwrap(pick?.index)
            XCTAssertEqual(pick?.bump, bumps[index])
            chosen.insert(index)
        }
        XCTAssertEqual(chosen, [1, 3, 4], "Cualquier ejercicio con subida puede tocar")
    }

    func testPlanSavedBeforeTheOptionDecodesItAsOff() throws {
        let calendar = GymCalendar.make()
        var config = TrainingPlanConfig.empty(today: Date(timeIntervalSince1970: 1_700_000_000), calendar: calendar)
        config.mode = .cycle
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any])
        json.removeValue(forKey: "surpriseOverload")
        let old = try JSONDecoder().decode(TrainingPlanConfig.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(old.surpriseOverload)
        XCTAssertEqual(old.mode, .cycle)

        config.surpriseOverload = true
        let roundTrip = try JSONDecoder().decode(TrainingPlanConfig.self, from: JSONEncoder().encode(config))
        XCTAssertEqual(roundTrip, config)
        XCTAssertTrue(roundTrip.appliesSurpriseOverload)
        config.mode = .none
        XCTAssertFalse(config.appliesSurpriseOverload, "Sin plan no se aplica")
    }
}
