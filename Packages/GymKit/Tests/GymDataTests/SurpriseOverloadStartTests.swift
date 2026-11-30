import XCTest
import SwiftData
import GymCore
@testable import GymData

/// Sobrecarga sorpresa al empezar desde una plantilla con el plan activado.
final class SurpriseOverloadStartTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private let day: TimeInterval = 24 * 3600
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    /// SplitMix64: azar reproducible.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    override func setUpWithError() throws {
        container = try GymPersistence.makeContainer(inMemory: true)
        context = ModelContext(container)
    }

    override func tearDown() {
        context = nil
        container = nil
    }

    private func template(_ name: String, _ exercises: [(String, Int)]) throws -> WorkoutTemplate {
        let template = WorkoutTemplate(name: name, createdAt: base.addingTimeInterval(-30 * day))
        context.insert(template)
        for (exercise, sets) in exercises {
            template.addExercise(try ExerciseDefinition.findOrCreate(named: exercise, in: context), targetSets: sets)
        }
        try context.save()
        return template
    }

    private func setPlan(mode: PlanMode, surprise: Bool) throws {
        try TrainingPlan.update(in: context, now: base.addingTimeInterval(-40 * day)) {
            $0.mode = mode
            $0.surpriseOverload = surprise
        }
        try context.save()
    }

    @discardableResult
    private func session(of template: WorkoutTemplate, daysAgo: Double, sets: [[(Double, Int)]]) throws -> Workout {
        let start = base.addingTimeInterval(-daysAgo * day)
        let workout = try Workout.start(in: context, at: start, from: template)
        for (entry, entrySets) in zip(workout.orderedExercises, sets) {
            for (weight, reps) in entrySets {
                try entry.completeSet(SetSample(weightKg: weight, reps: reps), in: context)
            }
        }
        try workout.finish(at: start.addingTimeInterval(3600))
        try context.save()
        return workout
    }

    private func bumps() throws -> [ExerciseOverloadBump] {
        try context.fetch(FetchDescriptor<ExerciseOverloadBump>())
    }

    func testDisabledOrWithoutPlanNothingIsBumped() throws {
        let torso = try template("Torso", [("Press banca", 2)])
        try session(of: torso, daysAgo: 3, sets: [[(80, 8), (80, 7)]])

        try Workout.start(in: context, at: base, from: torso).finish(at: base.addingTimeInterval(60))
        XCTAssertTrue(try bumps().isEmpty, "Sin plan guardado")

        try setPlan(mode: .weekly, surprise: false)
        try Workout.start(in: context, at: base.addingTimeInterval(day), from: torso).finish(at: base.addingTimeInterval(day + 60))
        XCTAssertTrue(try bumps().isEmpty, "Opción desactivada")

        try setPlan(mode: .none, surprise: true)
        try Workout.start(in: context, at: base.addingTimeInterval(2 * day), from: torso)
        XCTAssertTrue(try bumps().isEmpty, "Activada pero sin plan (ni semana ni ciclo)")
    }

    func testEnabledBumpsExactlyOneExerciseThatHasPreviousValues() throws {
        let torso = try template("Torso", [("Press banca", 2), ("Remo", 2), ("Fondos", 2)])
        // «Fondos» no se hizo la última vez: no tiene valores que subir.
        try session(of: torso, daysAgo: 3, sets: [[(80, 8), (80, 6)], [(60, 10), (60, 9)], []])
        try setPlan(mode: .cycle, surprise: true)

        var seen = Set<String>()
        for seed in UInt64(1)...30 {
            var generator = Seeded(state: seed)
            let workout = try Workout.start(in: context, at: base, from: torso, using: &generator)
            let records = try bumps()
            XCTAssertEqual(records.count, 1)
            let record = try XCTUnwrap(records.first)
            XCTAssertEqual(record.workoutID, workout.id)
            let exercise = try XCTUnwrap(workout.orderedExercises.first { $0.id == record.workoutExerciseID })
            seen.insert(exercise.name)
            switch exercise.name {
            case "Press banca": XCTAssertEqual(record.bump, .addRep(setIndex: 1))
            case "Remo": XCTAssertEqual(record.bump, .addRep(setIndex: 1))
            default: XCTFail("No debe subir un ejercicio sin valores anteriores: \(exercise.name)")
            }
            // Los valores sugeridos guardados son los reales de la sesión anterior (no se tocan).
            let prefill = try XCTUnwrap(try exercise.prefill(in: context))
            XCTAssertTrue(prefill.samples.allSatisfy { $0.reps <= 10 })
            context.delete(workout)
            try context.save()
        }
        XCTAssertEqual(seen, ["Press banca", "Remo"], "Cualquier ejercicio de la rutina puede tocar")
    }

    func testTwoSessionsWithTenRepsAtTheSameWeightAddTwoAndAHalfKilos() throws {
        let legs = try template("Pierna", [("Sentadilla", 2)])
        try session(of: legs, daysAgo: 7, sets: [[(100, 10), (100, 10)]])
        try session(of: legs, daysAgo: 3, sets: [[(100, 11), (100, 10)]])
        try setPlan(mode: .weekly, surprise: true)

        let workout = try Workout.start(in: context, at: base, from: legs)
        let squat = try XCTUnwrap(workout.orderedExercises.first)
        let record = try XCTUnwrap(try bumps().first)
        XCTAssertEqual(record.workoutExerciseID, squat.id)
        XCTAssertEqual(record.bump, .addWeight(kg: 2.5))
        let prefill = try XCTUnwrap(try squat.prefill(in: context))
        let suggested = try XCTUnwrap(record.bump).apply(to: prefill.samples)
        XCTAssertEqual(squat.plannedSets(target: 2, previous: suggested), [
            SetSample(weightKg: 102.5, reps: 11),
            SetSample(weightKg: 102.5, reps: 10),
        ])
    }

    func testNotReachedBumpDoesNotBecomeTheNewBase() throws {
        let legs = try template("Pierna", [("Sentadilla", 1)])
        try session(of: legs, daysAgo: 7, sets: [[(100, 8)]])
        try setPlan(mode: .weekly, surprise: true)

        // Toca +1 rep (100 × 9) pero solo salen 8: la siguiente sesión parte de 100 × 8.
        try session(of: legs, daysAgo: 3, sets: [[(100, 8)]])
        let next = try Workout.start(in: context, at: base, from: legs)
        XCTAssertEqual(try next.orderedExercises.first?.prefill(in: context)?.samples, [SetSample(weightKg: 100, reps: 8)])
        XCTAssertEqual(try bumps().map(\.bump), [.addRep(setIndex: 0)])
    }

    func testNewWorkoutClearsThePreviousBump() throws {
        let torso = try template("Torso", [("Press banca", 1)])
        try session(of: torso, daysAgo: 3, sets: [[(80, 8)]])
        try setPlan(mode: .weekly, surprise: true)
        let first = try Workout.start(in: context, at: base, from: torso)
        XCTAssertEqual(try bumps().count, 1)
        try first.finish(at: base.addingTimeInterval(60))
        try context.save()

        try Workout.start(in: context, at: base.addingTimeInterval(day))
        try context.save()
        XCTAssertTrue(try bumps().isEmpty)
    }
}
