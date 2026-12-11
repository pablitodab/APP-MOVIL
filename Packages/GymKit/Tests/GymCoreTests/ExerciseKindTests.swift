import XCTest
@testable import GymCore

final class ExerciseKindTests: XCTestCase {
    private func timed(_ seconds: Int, effort: SetEffort = .normal) -> SetSample {
        SetSample(weightKg: 0, reps: seconds, effort: effort, kind: .duration)
    }

    private func bodyweight(_ load: Double, _ reps: Int, effort: SetEffort = .normal) -> SetSample {
        SetSample(weightKg: load, reps: reps, effort: effort, kind: .bodyweight)
    }

    // MARK: Codable

    func testPrefillJSONWithoutKindDecodesAsWeightReps() throws {
        let legacy = #"[{"weightKg":80,"reps":8,"effort":"normal","side":"bilateral"}]"#
        let decoded = try JSONDecoder().decode([SetSample].self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded, [SetSample(weightKg: 80, reps: 8)])
    }

    func testKindRoundTrips() throws {
        let samples = [timed(45), bodyweight(-20, 8)]
        let data = try JSONEncoder().encode(samples)
        XCTAssertEqual(try JSONDecoder().decode([SetSample].self, from: data), samples)
    }

    // MARK: Series efectivas y volumen

    func testAssistedBodyweightSetIsWorkingButHasNoVolume() {
        let assisted = bodyweight(-20, 8)
        XCTAssertTrue(assisted.isWorkingSet)
        XCTAssertEqual(assisted.volumeKg, 0)
        // Con el tipo por defecto un peso negativo sigue sin ser válido.
        XCTAssertFalse(SetSample(weightKg: -20, reps: 8).isWorkingSet)
    }

    func testBodyweightVolumeCountsOnlyAddedLoad() {
        XCTAssertEqual(bodyweight(10, 5).volumeKg, 50)
        XCTAssertEqual(bodyweight(0, 12).volumeKg, 0)
    }

    func testTimedSetHasNoVolumeNorOneRepMax() {
        let plank = timed(60)
        XCTAssertTrue(plank.isWorkingSet)
        XCTAssertEqual(plank.volumeKg, 0)
        XCTAssertNil(plank.estimatedOneRepMaxKg)
        XCTAssertEqual(plank.durationSeconds, 60)
    }

    func testStatsSeparateSecondsFromReps() {
        let stats = ExerciseSessionStats(sets: [
            SetSample(weightKg: 80, reps: 8),
            timed(45),
            timed(30, effort: .warmup),
            bodyweight(0, 10),
        ])
        XCTAssertEqual(stats.workingSets, 3)
        XCTAssertEqual(stats.totalReps, 18)
        XCTAssertEqual(stats.totalSeconds, 45)
        XCTAssertEqual(stats.volumeKg, 640)
        XCTAssertNil(stats.kind)
    }

    func testTopSetOfTimedExerciseIsLongest() {
        let stats = ExerciseSessionStats(sets: [timed(40), timed(65), timed(50)])
        XCTAssertEqual(stats.topSet, timed(65))
        XCTAssertEqual(stats.kind, .duration)
        XCTAssertNil(stats.estimatedOneRepMaxKg)
    }

    func testBodyweightRecordsIgnoreAssistedRepsForMostReps() {
        let records = ExerciseRecords(sessions: [
            ExerciseSessionStats(sets: [bodyweight(-30, 15), bodyweight(0, 9)]),
            ExerciseSessionStats(sets: [bodyweight(5, 6)]),
        ])
        XCTAssertEqual(records.mostBodyweightReps, 9)
        XCTAssertEqual(records.heaviestSet, bodyweight(5, 6))
        XCTAssertNil(records.longestSetSeconds)
        XCTAssertNil(records.bestEstimatedOneRepMaxKg)
    }

    func testRecordsLongestTimedSet() {
        let records = ExerciseRecords(sessions: [
            ExerciseSessionStats(sets: [timed(40), timed(70)]),
            ExerciseSessionStats(sets: [timed(55)]),
        ])
        XCTAssertEqual(records.longestSetSeconds, 70)
    }

    // MARK: Progresión

    func testOneRepStepAddsFiveSecondsToTimedSets() {
        XCTAssertEqual(ProgressionStep.oneRep.apply(to: timed(60)).reps, 65)
        XCTAssertEqual(ProgressionStep.twoAndHalfKg.apply(to: timed(60)), timed(60))
    }

    func testWeightStepOnBodyweight() {
        // Lastre: sube.
        XCTAssertEqual(ProgressionStep.twoAndHalfKg.apply(to: bodyweight(5, 6)).weightKg, 7.5)
        // Asistencia: baja, sin pasar a lastre.
        XCTAssertEqual(ProgressionStep.twoAndHalfKg.apply(to: bodyweight(-20, 8)).weightKg, -17.5)
        XCTAssertEqual(ProgressionStep.twoAndHalfKg.apply(to: bodyweight(-1, 8)).weightKg, 0)
        // Solo el cuerpo: no se añade lastre por sorpresa.
        XCTAssertEqual(ProgressionStep.oneKg.apply(to: bodyweight(0, 8)).weightKg, 0)
    }

    func testSurpriseOverloadOnTimedAddsSecondsNeverWeight() {
        let session = [timed(60), timed(45)]
        let bump = SurpriseOverload.bump(history: [session, session])
        XCTAssertEqual(bump, .addRep(setIndex: 1))
        XCTAssertEqual(bump?.apply(to: session), [timed(60), timed(50)])
    }

    func testSurpriseOverloadStopsAtTimedCap() {
        XCTAssertNil(SurpriseOverload.bump(history: [[timed(600)]]))
    }

    func testSurpriseOverloadReducesAssistanceWhenTargetReached() {
        let session = [bodyweight(-20, 10), bodyweight(-20, 11)]
        let bump = SurpriseOverload.bump(history: [session, session])
        XCTAssertEqual(bump, .addWeight(kg: 2.5))
        XCTAssertEqual(bump?.apply(to: session).map(\.weightKg), [-17.5, -17.5])
    }

    func testSurpriseOverloadOnPlainBodyweightAddsRep() {
        let session = [bodyweight(0, 12), bodyweight(0, 10)]
        XCTAssertEqual(SurpriseOverload.bump(history: [session, session]), .addRep(setIndex: 1))
    }
}

final class PersonalRecordsTests: XCTestCase {
    private func set(_ kg: Double, _ reps: Int, kind: ExerciseKind = .weightReps, effort: SetEffort = .normal) -> SetSample {
        SetSample(weightKg: kg, reps: reps, effort: effort, kind: kind)
    }

    func testFirstTimeIsNotARecord() {
        XCTAssertEqual(PersonalRecords.beaten(by: set(100, 5), previous: []), [])
        // Los calentamientos anteriores no cuentan como historial.
        XCTAssertEqual(PersonalRecords.beaten(by: set(100, 5), previous: [set(60, 10, effort: .warmup)]), [])
    }

    func testHeavierWeightAndBetterOneRepMax() {
        let records = PersonalRecords.beaten(by: set(105, 4), previous: [set(100, 5), set(90, 8)])
        XCTAssertEqual(records.map(\.metric), [.estimatedOneRepMax, .heaviestWeight])
        XCTAssertEqual(records[1].value, 105)
        XCTAssertEqual(records[1].previous, 100)
        XCTAssertEqual(records[0].previous, 100 * (1 + 5.0 / 30), accuracy: 0.001)
    }

    func testMoreRepsAtSameWeightIsOneRepMaxRecordOnly() {
        let records = PersonalRecords.beaten(by: set(100, 6), previous: [set(100, 5)])
        XCTAssertEqual(records.map(\.metric), [.estimatedOneRepMax])
    }

    func testEqualIsNotARecordAndWarmupNeverIs() {
        XCTAssertEqual(PersonalRecords.beaten(by: set(100, 5), previous: [set(100, 5)]), [])
        XCTAssertEqual(PersonalRecords.beaten(by: set(200, 5, effort: .warmup), previous: [set(100, 5)]), [])
    }

    func testLongestDuration() {
        let records = PersonalRecords.beaten(by: set(0, 75, kind: .duration), previous: [set(0, 60, kind: .duration)])
        XCTAssertEqual(records, [PersonalRecord(metric: .longestDuration, value: 75, previous: 60, set: set(0, 75, kind: .duration))])
        XCTAssertEqual(PersonalRecords.beaten(by: set(0, 50, kind: .duration), previous: [set(0, 60, kind: .duration)]), [])
    }

    func testBodyweightRepsCompareAgainstSameOrHarderLoad() {
        let history = [set(0, 9, kind: .bodyweight), set(-20, 12, kind: .bodyweight)]
        // 10 sin asistencia: mejor que 9 sin asistencia (las 12 asistidas no cuentan).
        XCTAssertEqual(PersonalRecords.beaten(by: set(0, 10, kind: .bodyweight), previous: history).map(\.metric), [.mostReps])
        // 11 con −20: ya hizo 12 con −20.
        XCTAssertEqual(PersonalRecords.beaten(by: set(-20, 11, kind: .bodyweight), previous: history), [])
        // 8 con −10: con −10 o más difícil lo máximo eran 9 (sin asistencia).
        XCTAssertEqual(PersonalRecords.beaten(by: set(-10, 8, kind: .bodyweight), previous: history), [])
    }

    func testBodyweightAddedLoad() {
        let history = [set(0, 9, kind: .bodyweight), set(5, 5, kind: .bodyweight)]
        let records = PersonalRecords.beaten(by: set(7.5, 3, kind: .bodyweight), previous: history)
        XCTAssertEqual(records.map(\.metric), [.heaviestLoad])
        XCTAssertEqual(records.first?.previous, 5)
    }

    func testSessionKeepsBestOfDayAgainstPreviousMark() {
        let previous = [set(100, 5)]
        let today = [set(60, 10, effort: .warmup), set(102.5, 5), set(105, 4), set(100, 5)]
        let records = PersonalRecords.session(today, previous: previous)
        let weight = records.first { $0.metric == .heaviestWeight }
        XCTAssertEqual(weight?.value, 105)
        XCTAssertEqual(weight?.previous, 100)
        XCTAssertEqual(records.filter { $0.metric == .heaviestWeight }.count, 1)
    }
}
