import XCTest
import SwiftData
import GymCore
@testable import GymData

/// Ida y vuelta de la copia de seguridad contra SwiftData real: exportar, restaurar en otro
/// almacén y volver a exportar debe dar exactamente lo mismo, con todos los modelos de V8.
final class BackupStoreTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_765_000_000.25)

    /// Un almacén con al menos un registro de cada modelo del esquema actual.
    private func populate(_ context: ModelContext) throws {
        let bench = ExerciseDefinition(name: "Press banca", createdAt: base)
        context.insert(bench)
        try bench.setMuscles([.chest, .triceps], in: context)
        let row = ExerciseDefinition(name: "Remo con barra", createdAt: base.addingTimeInterval(1))
        context.insert(row)
        let plank = ExerciseDefinition(name: "Plancha", createdAt: base.addingTimeInterval(2))
        context.insert(plank)
        try plank.setKind(.duration, in: context)

        let finished = Workout(startedAt: base, title: "Empuje", notes: "Buen día", intensity: .vigorous, bodyWeightKg: 78.4)
        context.insert(finished)
        let benchEntry = finished.addExercise(bench)
        benchEntry.notes = "Agarre cerrado"
        benchEntry.addSet(weightKg: 40, reps: 10, effort: .warmup)
        benchEntry.addSet(weightKg: 62.5, reps: 8)
        benchEntry.addSet(weightKg: 0.1 + 0.2, reps: 7, side: .left)
        let rowEntry = finished.addExercise(row)
        rowEntry.addSet(weightKg: 60, reps: 10)
        try finished.finish(at: base.addingTimeInterval(3_600.5))
        finished.healthKitWorkoutID = UUID()

        // Un ejercicio sin definición (el catálogo se borró a mano).
        let orphan = WorkoutExercise(orderIndex: 2)
        finished.exercises.append(orphan)
        orphan.addSet(weightKg: 10, reps: 12)
        // Ejercicio por tiempo (V8): las series guardan segundos en `reps`.
        finished.addExercise(plank).addSet(weightKg: 0, reps: 75)

        let inProgress = Workout(startedAt: base.addingTimeInterval(86_400))
        context.insert(inProgress)
        let current = inProgress.addExercise(bench)

        let template = WorkoutTemplate(name: "Empuje", createdAt: base)
        template.lastUsedAt = base.addingTimeInterval(86_400)
        context.insert(template)
        template.addExercise(bench, targetSets: 4)
        let gone = template.addExercise(row, targetSets: 3)
        gone.definitionID = UUID() // ejercicio borrado del catálogo: se recrea al usarla

        context.insert(WorkoutTemplateUse(workoutID: finished.id, templateID: template.id))
        context.insert(WorkoutTemplateUse(workoutID: inProgress.id, templateID: template.id))
        context.insert(ExerciseSetTarget(workoutExerciseID: current.id, workoutID: inProgress.id, targetSets: 4))
        context.insert(ExercisePrefill(
            workoutExerciseID: current.id,
            workoutID: inProgress.id,
            sourceWorkoutID: finished.id,
            sourceDate: finished.startedAt,
            samples: [SetSample(weightKg: 62.5, reps: 8)]
        ))
        context.insert(ExerciseOverloadBump(workoutExerciseID: current.id, workoutID: inProgress.id, bump: .addWeight(kg: 2.5)))

        try TrainingPlan.update(in: context, now: base) { config in
            config.mode = .cycle
            config.cycle.append(templateID: template.id, today: base, calendar: GymCalendar.make())
            config.cycle.append(templateID: nil, today: base, calendar: GymCalendar.make())
        }

        let treadmill = try CardioActivity.create(named: "Cinta", equipment: .treadmill, muscles: [.quadriceps], in: context)
        try CardioSession.log(
            CardioSessionInput(date: base, durationSeconds: 1_800, distanceKm: 4.2, gait: .walking, inclinePercent: 8, speedKmh: 5.5, rpe: 6, averageHeartRate: 128, maxHeartRate: 151, notes: "Cuesta"),
            activity: treadmill,
            in: context,
            now: base.addingTimeInterval(4_000)
        )
        let unlinked = CardioSession(input: CardioSessionInput(date: base, durationSeconds: 600))
        context.insert(unlinked)

        try VO2MaxReading.log(value: 44.1, at: base, in: context)
        context.insert(VO2MaxReading(measuredAt: base.addingTimeInterval(60), value: 45, source: .health))

        try context.save()
    }

    private func freshContext() throws -> (ModelContainer, ModelContext) {
        let container = try GymPersistence.makeContainer(inMemory: true)
        return (container, ModelContext(container))
    }

    private func counts(_ context: ModelContext) throws -> [Int] {
        [
            try context.fetchCount(FetchDescriptor<Workout>()),
            try context.fetchCount(FetchDescriptor<WorkoutExercise>()),
            try context.fetchCount(FetchDescriptor<WorkoutSet>()),
            try context.fetchCount(FetchDescriptor<ExerciseDefinition>()),
            try context.fetchCount(FetchDescriptor<ExerciseMuscles>()),
            try context.fetchCount(FetchDescriptor<WorkoutTemplate>()),
            try context.fetchCount(FetchDescriptor<TemplateExercise>()),
            try context.fetchCount(FetchDescriptor<ExerciseSetTarget>()),
            try context.fetchCount(FetchDescriptor<CardioActivity>()),
            try context.fetchCount(FetchDescriptor<CardioSession>()),
            try context.fetchCount(FetchDescriptor<VO2MaxReading>()),
            try context.fetchCount(FetchDescriptor<WorkoutTemplateUse>()),
            try context.fetchCount(FetchDescriptor<ExercisePrefill>()),
            try context.fetchCount(FetchDescriptor<TrainingPlan>()),
            try context.fetchCount(FetchDescriptor<ExerciseOverloadBump>()),
            try context.fetchCount(FetchDescriptor<ExerciseKindSetting>()),
        ]
    }

    func testExportCoversEveryModelOfTheSchema() throws {
        // Si se añade un modelo al esquema, hay que añadirlo a la copia (y a esta prueba).
        XCTAssertEqual(GymSchemaCurrent.models.count, 16)
        XCTAssertEqual(GymBackup.currentSchemaVersion, "8.0.0")

        let (_, context) = try freshContext()
        try populate(context)
        XCTAssertFalse(try counts(context).contains(0), "Falta algún modelo en los datos de prueba")

        let backup = try GymBackup.make(from: context, now: base)
        XCTAssertEqual(backup.exerciseDefinitions.count, 3)
        XCTAssertEqual(backup.exerciseMuscles.count, 1)
        XCTAssertEqual(backup.workouts.count, 2)
        XCTAssertEqual(backup.workouts.flatMap(\.exercises).count, 5)
        XCTAssertEqual(backup.workouts.flatMap(\.exercises).flatMap(\.sets).count, 6)
        XCTAssertEqual(backup.templates.flatMap(\.exercises).count, 2)
        XCTAssertEqual(backup.exerciseSetTargets.count, 1)
        XCTAssertEqual(backup.cardioActivities.count, 1)
        XCTAssertEqual(backup.cardioSessions.count, 2)
        XCTAssertEqual(backup.vo2MaxReadings.count, 2)
        XCTAssertEqual(backup.workoutTemplateUses.count, 2)
        XCTAssertEqual(backup.exercisePrefills.count, 1)
        XCTAssertEqual(backup.trainingPlans.count, 1)
        XCTAssertEqual(backup.overloadBumps.count, 1)
        let plankID = try XCTUnwrap(backup.exerciseDefinitions.first { $0.name == "Plancha" }?.id)
        XCTAssertEqual(backup.exerciseKinds, [GymBackup.ExerciseKindRecord(definitionID: plankID, kindRaw: "duration")])
        XCTAssertEqual(backup.summary.finishedWorkouts, 1)
        XCTAssertEqual(backup.summary.inProgressWorkouts, 1)
    }

    func testRoundTripThroughJSONRestoresEverythingExactly() throws {
        let (_, source) = try freshContext()
        try populate(source)
        let original = try GymBackup.make(from: source, now: base)
        let decoded = try GymBackup.decode(original.encoded())

        let (targetContainer, target) = try freshContext()
        try decoded.restore(into: target)

        let reexported = try GymBackup.make(from: ModelContext(targetContainer), now: base)
        XCTAssertEqual(reexported, decoded)
        XCTAssertEqual(try reexported.encoded(), try decoded.encoded())
        XCTAssertEqual(try counts(target), try counts(source))

        // La lógica de la app sigue funcionando con los datos restaurados.
        let check = ModelContext(targetContainer)
        let workouts = try check.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))
        XCTAssertEqual(workouts[0].orderedExercises.map(\.name), ["Press banca", "Remo con barra", "Ejercicio sin nombre", "Plancha"])
        XCTAssertEqual(workouts[0].orderedExercises[3].samples, [SetSample(weightKg: 0, reps: 75, kind: .duration)])
        XCTAssertEqual(workouts[0].orderedExercises[0].orderedSets.map(\.effort), [.warmup, .normal, .normal])
        XCTAssertEqual(workouts[0].orderedExercises[0].orderedSets[2].weightKg, 0.1 + 0.2)
        XCTAssertEqual(workouts[0].intensity, .vigorous)
        XCTAssertTrue(workouts[0].isSyncedToHealth)
        XCTAssertTrue(workouts[1].isInProgress)
        let bench = try XCTUnwrap(workouts[0].orderedExercises[0].definition)
        XCTAssertEqual(try bench.muscles(in: check), [.chest, .triceps])
        XCTAssertEqual(bench.entries.count, 2)
        let session = try XCTUnwrap(try check.fetch(FetchDescriptor<CardioSession>()).first { $0.activity != nil })
        XCTAssertEqual(session.activity?.equipment, .treadmill)
        XCTAssertEqual(session.gait, .walking)
        XCTAssertEqual(try TrainingPlan.savedConfig(in: check)?.mode, .cycle)
        XCTAssertEqual(try workouts[1].prefills(in: check).values.first?.samples, [SetSample(weightKg: 62.5, reps: 8)])
        XCTAssertEqual(try check.fetch(FetchDescriptor<ExerciseOverloadBump>()).first?.bump, .addWeight(kg: 2.5))
        let template = try XCTUnwrap(try check.fetch(FetchDescriptor<WorkoutTemplate>()).first)
        XCTAssertEqual(try template.lastSession(before: base.addingTimeInterval(86_400), in: check)?.id, workouts[0].id)
    }

    func testRestoringOverTheSameDataDoesNotDuplicate() throws {
        let (container, context) = try freshContext()
        try populate(context)
        let backup = try GymBackup.decode(GymBackup.make(from: context, now: base).encoded())
        let before = try counts(context)

        try backup.restore(into: context)
        try backup.restore(into: context)

        XCTAssertEqual(try counts(ModelContext(container)), before)
        XCTAssertEqual(try GymBackup.make(from: ModelContext(container), now: base), backup)
    }

    func testRestoreReplacesDataThatIsNotInTheBackup() throws {
        let (_, source) = try freshContext()
        try populate(source)
        let backup = try GymBackup.make(from: source, now: base)

        let (container, target) = try freshContext()
        let extra = Workout(startedAt: base.addingTimeInterval(-86_400), title: "Solo en el destino")
        target.insert(extra)
        extra.addExercise(try ExerciseDefinition.findOrCreate(named: "Sentadilla", in: target)).addSet(weightKg: 100, reps: 5)
        try target.save()

        try backup.restore(into: target)

        let check = ModelContext(container)
        XCTAssertFalse(try check.fetch(FetchDescriptor<Workout>()).contains { $0.title == "Solo en el destino" })
        XCTAssertNil(try ExerciseDefinition.existing(normalizedName: ExerciseName.normalizedKey("Sentadilla"), in: check))
        XCTAssertEqual(try counts(check), try counts(source))
    }

    func testInvalidBackupLeavesTheStoreUntouched() throws {
        let (container, context) = try freshContext()
        try populate(context)
        let before = try GymBackup.make(from: context, now: base)

        var broken = before
        broken.workouts[0].exercises[0].definitionID = UUID()
        XCTAssertThrowsError(try broken.restore(into: context))

        XCTAssertEqual(try GymBackup.make(from: ModelContext(container), now: base), before)
    }

    func testRestoreSurvivesReopeningTheStoreOnDisk() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("backup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("GymTracker.store")

        let (_, source) = try freshContext()
        try populate(source)
        let backup = try GymBackup.decode(GymBackup.make(from: source, now: base).encoded())

        do {
            let container = try GymPersistence.makeContainer(storeURL: storeURL)
            try backup.restore(into: ModelContext(container))
        }
        let reopened = try GymPersistence.makeContainer(storeURL: storeURL)
        XCTAssertEqual(try GymBackup.make(from: ModelContext(reopened), now: base), backup)
    }
}
