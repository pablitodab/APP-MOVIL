import XCTest
import SwiftData
import GymCore
@testable import GymData

final class ExerciseKindModelTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        container = try GymPersistence.makeContainer(inMemory: true)
        context = ModelContext(container)
    }

    override func tearDown() {
        context = nil
        container = nil
    }

    func testExercisesWithoutRowAreWeightReps() throws {
        let press = try ExerciseDefinition.create(named: "Press banca", muscles: [.chest], in: context)
        try context.save()
        XCTAssertEqual(press.kind, .weightReps)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ExerciseKindSetting>()), 0)
    }

    func testCreateWithKindStoresOnlyNonDefault() throws {
        let plank = try ExerciseDefinition.create(named: "Plancha", muscles: [.abs], kind: .duration, in: context)
        _ = try ExerciseDefinition.create(named: "Remo", muscles: [.back], kind: .weightReps, in: context)
        try context.save()
        XCTAssertEqual(plank.kind, .duration)
        XCTAssertEqual(try ExerciseKindSetting.all(in: context), [plank.id: .duration])
    }

    func testKindIsLockedOnceSetsAreLogged() throws {
        let pullUp = try ExerciseDefinition.create(named: "Dominadas", muscles: [.back], kind: .bodyweight, in: context)
        // Sin series se puede cambiar, y volver al tipo por defecto borra la fila.
        try pullUp.setKind(.weightReps, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ExerciseKindSetting>()), 0)
        try pullUp.setKind(.bodyweight, in: context)

        let workout = try Workout.start(in: context, at: start)
        workout.addExercise(pullUp).addSet(weightKg: -20, reps: 8)
        try context.save()

        XCTAssertThrowsError(try pullUp.setKind(.duration, in: context)) { error in
            XCTAssertEqual(error as? ExerciseKindError, .hasLoggedSets)
        }
        XCTAssertNoThrow(try pullUp.setKind(.bodyweight, in: context), "Repetir el mismo tipo no falla")
        XCTAssertEqual(pullUp.kind, .bodyweight)
    }

    func testSamplesCarryKindAndStatsUseIt() throws {
        let pullUp = try ExerciseDefinition.create(named: "Dominadas", muscles: [.back], kind: .bodyweight, in: context)
        let plank = try ExerciseDefinition.create(named: "Plancha", muscles: [.abs], kind: .duration, in: context)
        let press = try ExerciseDefinition.create(named: "Press banca", muscles: [.chest], in: context)
        let workout = try Workout.start(in: context, at: start)
        workout.addExercise(pullUp).addSet(weightKg: -20, reps: 8)
        workout.addExercise(plank).addSet(weightKg: 0, reps: 60)
        workout.addExercise(press).addSet(weightKg: 80, reps: 8)
        try workout.finish(at: start.addingTimeInterval(3600))
        try context.save()

        let entries = workout.orderedExercises
        XCTAssertEqual(entries[0].samples, [SetSample(weightKg: -20, reps: 8, kind: .bodyweight)])
        XCTAssertEqual(entries[1].samples.first?.durationSeconds, 60)
        let totals = workout.totals
        XCTAssertEqual(totals.workingSets, 3, "La serie asistida cuenta como efectiva")
        XCTAssertEqual(totals.totalReps, 16)
        XCTAssertEqual(totals.totalSeconds, 60)
        XCTAssertEqual(totals.volumeKg, 640)

        let muscles = workout.muscleSetEntries(
            musclesByDefinition: ExerciseMuscles.byDefinition(try context.fetch(FetchDescriptor<ExerciseMuscles>())),
            kinds: try ExerciseKindSetting.all(in: context)
        )
        XCTAssertEqual(muscles.map(\.workingSets), [1, 1, 1])
    }

    func testPersonalRecordsComparePreviousFinishedWorkoutsOnly() throws {
        let plank = try ExerciseDefinition.create(named: "Plancha", muscles: [.abs], kind: .duration, in: context)
        let press = try ExerciseDefinition.create(named: "Press banca", muscles: [.chest], in: context)

        let first = try Workout.start(in: context, at: start)
        first.addExercise(plank).addSet(weightKg: 0, reps: 60)
        first.addExercise(press).addSet(weightKg: 80, reps: 8)
        try first.finish(at: start.addingTimeInterval(3600))
        XCTAssertTrue(first.personalRecords().isEmpty, "La primera vez no hay récord")

        let second = try Workout.start(in: context, at: start.addingTimeInterval(86_400))
        let plankEntry = second.addExercise(plank)
        plankEntry.addSet(weightKg: 0, reps: 70)
        plankEntry.addSet(weightKg: 0, reps: 75)
        second.addExercise(press).addSet(weightKg: 80, reps: 6)
        try context.save()

        XCTAssertEqual(plank.samples(before: second), [SetSample(weightKg: 0, reps: 60, kind: .duration)])
        let records = second.personalRecords()
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.exercise.definition?.id, plank.id)
        XCTAssertEqual(records.first?.records.map(\.metric), [.longestDuration])
        XCTAssertEqual(records.first?.records.first?.value, 75)
        XCTAssertEqual(records.first?.records.first?.previous, 60)
    }

    func testTemplatePrefillKeepsKind() throws {
        let plank = try ExerciseDefinition.create(named: "Plancha", muscles: [.abs], kind: .duration, in: context)
        let template = WorkoutTemplate(name: "Core")
        context.insert(template)
        template.addExercise(plank, targetSets: 1)
        let first = try Workout.start(in: context, at: start, from: template)
        try first.orderedExercises[0].completeSet(SetSample(weightKg: 0, reps: 60, kind: .duration), in: context)
        try first.finish(at: start.addingTimeInterval(1800))
        try context.save()

        let next = try Workout.start(in: context, at: start.addingTimeInterval(86_400), from: template)
        let prefill = try XCTUnwrap(try next.orderedExercises[0].prefill(in: context))
        XCTAssertEqual(prefill.samples, [SetSample(weightKg: 0, reps: 60, kind: .duration)])
        XCTAssertEqual(ProgressionStep.oneRep.apply(to: prefill.samples).first?.reps, 65)
    }

    func testDeleteFromCatalogRemovesKindRow() throws {
        let plank = try ExerciseDefinition.create(named: "Plancha", muscles: [.abs], kind: .duration, in: context)
        try context.save()
        try plank.deleteFromCatalog(in: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ExerciseKindSetting>()), 0)
    }
}
