import XCTest
@testable import GymCore

final class BackupFormatTests: XCTestCase {
    /// Con fracciones por debajo del milisegundo, que la copia redondea.
    private let base = Date(timeIntervalSince1970: 1_765_000_000.123_456)
    /// Segundos exactos: se leen igual que se escribieron.
    private let exact = Date(timeIntervalSince1970: 1_765_000_000)

    private func sample() -> GymBackup {
        let bench = UUID()
        let treadmill = UUID()
        let workoutID = UUID()
        let exerciseID = UUID()
        var bridge = HealthBridgeState()
        bridge.days = [HealthDaySummary(day: Date(timeIntervalSince1970: 1_764_975_600), steps: 9123, walkingRunningDistanceMeters: 6400, exerciseMinutes: 41, activeEnergyKcal: 512.5, basalEnergyKcal: 1720)]
        bridge.bodyMass = BodyMassReading(kg: 78.4, date: exact)
        bridge.lastImportAt = exact
        return GymBackup(
            exportedAt: base,
            schemaVersion: "7.0.0",
            appVersion: "0.1.0 (49)",
            exerciseDefinitions: [.init(id: bench, name: "Press banca", normalizedName: "press banca", createdAt: base)],
            exerciseMuscles: [.init(definitionID: bench, musclesRaw: "chest,triceps")],
            workouts: [
                .init(
                    id: workoutID,
                    startedAt: base,
                    endedAt: base.addingTimeInterval(3600.5),
                    title: "Empuje",
                    notes: "Buen día",
                    intensityRaw: "moderate",
                    bodyWeightKg: 78.4,
                    estimatedActiveKcal: 301.7,
                    healthKitWorkoutID: UUID(),
                    exercises: [
                        .init(id: exerciseID, orderIndex: 0, notes: "", definitionID: bench, sets: [
                            .init(id: UUID(), orderIndex: 0, weightKg: 62.5, reps: 8, effortRaw: "normal", sideRaw: "bilateral"),
                            .init(id: UUID(), orderIndex: 1, weightKg: 0.1 + 0.2, reps: 7, effortRaw: "warmup", sideRaw: "left"),
                        ]),
                    ]
                ),
            ],
            templates: [.init(id: UUID(), name: "Empuje", createdAt: base, lastUsedAt: nil, exercises: [
                .init(id: UUID(), orderIndex: 0, definitionID: bench, exerciseName: "Press banca", targetSets: 4),
            ])],
            exerciseSetTargets: [.init(workoutExerciseID: exerciseID, workoutID: workoutID, targetSets: 3)],
            cardioActivities: [.init(id: treadmill, name: "Cinta", normalizedName: "cinta", equipmentRaw: "treadmill", musclesRaw: "", createdAt: base)],
            cardioSessions: [.init(id: UUID(), activityID: treadmill, performedAt: base, durationSeconds: 1800, distanceKm: 4.2, gaitRaw: "walk", inclinePercent: 8, speedKmh: 5.5, level: nil, rpe: 6, averageHeartRate: 128, maxHeartRate: 151, notes: "", createdAt: base)],
            vo2MaxReadings: [.init(id: UUID(), measuredAt: base, value: 44.1, sourceRaw: "health")],
            workoutTemplateUses: [.init(workoutID: workoutID, templateID: UUID())],
            exercisePrefills: [.init(workoutExerciseID: exerciseID, workoutID: workoutID, sourceWorkoutID: UUID(), sourceDate: base, samplesData: Data("[]".utf8))],
            trainingPlans: [.init(id: UUID(), configData: Data("{\"mode\":\"cycle\"}".utf8), updatedAt: exact)],
            overloadBumps: [.init(workoutExerciseID: exerciseID, workoutID: workoutID, kindRaw: "weight", setIndex: 0, amountKg: 2.5)],
            exerciseKinds: [.init(definitionID: bench, kindRaw: ExerciseKind.bodyweight.rawValue)],
            healthBridge: bridge
        )
    }

    func testRoundTripIsStableAfterTheFirstEncoding() throws {
        let original = sample()
        let once = try GymBackup.decode(original.encoded())
        let twice = try GymBackup.decode(once.encoded())
        XCTAssertEqual(once, twice)
        XCTAssertEqual(try once.encoded(), try twice.encoded())

        // Todo igual salvo las fechas, redondeadas al milisegundo.
        XCTAssertEqual(once.workouts, original.workouts.map { workout in
            var copy = workout
            copy.startedAt = once.workouts[0].startedAt
            copy.endedAt = once.workouts[0].endedAt
            return copy
        })
        XCTAssertEqual(once.workouts[0].startedAt.timeIntervalSince1970, original.workouts[0].startedAt.timeIntervalSince1970, accuracy: 0.0005)
        XCTAssertEqual(once.workouts[0].exercises[0].sets[1].weightKg, 0.1 + 0.2)
        XCTAssertEqual(once.healthBridge, original.healthBridge)
        XCTAssertEqual(once.trainingPlans, original.trainingPlans)
        XCTAssertEqual(once.overloadBumps, original.overloadBumps)
        XCTAssertEqual(once.exerciseKinds, original.exerciseKinds)
        XCTAssertEqual(once.cardioSessions.map(\.id), original.cardioSessions.map(\.id))
    }

    func testDatesAreReadableUTCWithMilliseconds() throws {
        XCTAssertEqual(BackupDateCoding.string(from: Date(timeIntervalSince1970: 1_765_480_000.25)), "2025-12-11T19:06:40.250Z")
        XCTAssertEqual(BackupDateCoding.string(from: Date(timeIntervalSince1970: 0)), "1970-01-01T00:00:00.000Z")
        XCTAssertEqual(BackupDateCoding.date(from: "2025-12-11T19:06:40.250Z")?.timeIntervalSince1970, 1_765_480_000.25)
        XCTAssertEqual(BackupDateCoding.date(from: "2025-12-11T19:06:40Z")?.timeIntervalSince1970, 1_765_480_000)
        XCTAssertNil(BackupDateCoding.date(from: "11/12/2025"))
        XCTAssertNil(BackupDateCoding.date(from: "2025-12-11T19:06:40.2x0Z"))
        let json = String(decoding: try sample().encoded(), as: UTF8.self)
        XCTAssertTrue(json.contains("\"exportedAt\" : \"2025-12-06T05:46:40.123Z\""), json)
    }

    func testMissingListsDecodeAsEmpty() throws {
        let json = """
        {"format":"gymtracker-backup","formatVersion":1,"exportedAt":"2026-12-11T19:00:00.000Z",
         "workouts":[{"id":"\(UUID().uuidString)","startedAt":"2026-12-11T18:00:00.000Z","title":"","notes":"","intensityRaw":"moderate","exercises":[]}]}
        """
        let backup = try GymBackup.decode(Data(json.utf8))
        XCTAssertEqual(backup.workouts.count, 1)
        XCTAssertNil(backup.workouts[0].endedAt)
        XCTAssertEqual(backup.templates, [])
        XCTAssertEqual(backup.exerciseKinds, [], "Copia anterior a V8: todo es de repeticiones y peso")
        XCTAssertNil(backup.healthBridge)
        XCTAssertEqual(backup.summary.inProgressWorkouts, 1)
    }

    func testRejectsFilesThatAreNotABackup() {
        XCTAssertThrowsError(try GymBackup.decode(Data("hola".utf8))) {
            XCTAssertEqual($0 as? GymBackupError, .unreadable("no es JSON válido"))
        }
        XCTAssertThrowsError(try GymBackup.decode(Data("{\"steps\":3}".utf8))) {
            XCTAssertEqual($0 as? GymBackupError, .notABackup)
        }
        XCTAssertThrowsError(try GymBackup.decode(Data("{\"format\":\"gymtracker-backup\",\"formatVersion\":99}".utf8))) {
            XCTAssertEqual($0 as? GymBackupError, .newerFormat(99))
        }
    }

    func testRejectsDuplicatesAndBrokenReferences() throws {
        var duplicated = sample()
        duplicated.workouts.append(duplicated.workouts[0])
        XCTAssertThrowsError(try GymBackup.decode(duplicated.encoded())) {
            XCTAssertEqual($0 as? GymBackupError, .duplicateID(kind: "entrenamientos", id: duplicated.workouts[0].id))
        }

        var orphan = sample()
        let missing = UUID()
        orphan.workouts[0].exercises[0].definitionID = missing
        XCTAssertThrowsError(try GymBackup.decode(orphan.encoded())) {
            XCTAssertEqual($0 as? GymBackupError, .missingReference(kind: "el ejercicio de un entrenamiento", id: missing))
        }

        var orphanCardio = sample()
        orphanCardio.cardioSessions[0].activityID = missing
        XCTAssertThrowsError(try orphanCardio.validate())

        // Una plantilla que apunta a un ejercicio borrado es válida: la app lo recrea.
        var template = sample()
        template.templates[0].exercises[0].definitionID = missing
        XCTAssertNoThrow(try template.validate())
    }

    func testSummaryCountsWhatWillBeRestored() {
        let summary = sample().summary
        XCTAssertEqual(summary.finishedWorkouts, 1)
        XCTAssertEqual(summary.inProgressWorkouts, 0)
        XCTAssertEqual(summary.sets, 2)
        XCTAssertEqual(summary.exercises, 1)
        XCTAssertEqual(summary.cardioSessions, 1)
        XCTAssertEqual(summary.healthDays, 1)
        XCTAssertEqual(summary.lastWorkout, base)
    }

    func testBridgeStoreReplacesItsState() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bridge-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = HealthBridgeStore(fileURL: url)
        let state = try XCTUnwrap(sample().healthBridge)
        try await store.replaceState(state)
        let snapshot = await store.snapshot()
        XCTAssertEqual(snapshot, state)
        let reopened = await HealthBridgeStore(fileURL: url).snapshot()
        XCTAssertEqual(reopened, state)
    }
}
