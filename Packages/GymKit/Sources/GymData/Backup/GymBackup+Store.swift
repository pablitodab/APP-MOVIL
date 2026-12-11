import Foundation
import SwiftData
import GymCore

// Volcado y restauración del almacén de SwiftData a/desde `GymBackup` (formato en GymCore).
//
// Al añadir un modelo o un campo al esquema hay que añadirlo aquí (exportar y restaurar),
// en `GymBackup` y en `BackupStoreTests`, que comprueba que no se pierde nada.

extension GymBackup {
    /// Versión del esquema que se exporta (`GymSchemaCurrent`).
    public static var currentSchemaVersion: String {
        let version = GymSchemaCurrent.versionIdentifier
        return "\(version.major).\(version.minor).\(version.patch)"
    }

    /// Copia de todo lo que hay en el almacén, en un orden estable.
    ///
    /// - Parameter healthBridge: datos del puente con Salud (`HealthBridgeStore.snapshot()`),
    ///   que viven fuera de SwiftData.
    public static func make(
        from context: ModelContext,
        healthBridge: HealthBridgeState? = nil,
        appVersion: String? = nil,
        now: Date = .now
    ) throws -> GymBackup {
        let definitions = try context.fetch(FetchDescriptor<ExerciseDefinition>())
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        let workouts = try context.fetch(FetchDescriptor<Workout>())
            .sorted { ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString) }
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        let activities = try context.fetch(FetchDescriptor<CardioActivity>())
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        let sessions = try context.fetch(FetchDescriptor<CardioSession>())
            .sorted { ($0.performedAt, $0.id.uuidString) < ($1.performedAt, $1.id.uuidString) }
        let readings = try context.fetch(FetchDescriptor<VO2MaxReading>())
            .sorted { ($0.measuredAt, $0.id.uuidString) < ($1.measuredAt, $1.id.uuidString) }

        return GymBackup(
            exportedAt: now,
            schemaVersion: currentSchemaVersion,
            appVersion: appVersion,
            exerciseDefinitions: definitions.map {
                ExerciseDefinitionRecord(id: $0.id, name: $0.name, normalizedName: $0.normalizedName, createdAt: $0.createdAt)
            },
            exerciseMuscles: try context.fetch(FetchDescriptor<ExerciseMuscles>())
                .map { ExerciseMusclesRecord(definitionID: $0.definitionID, musclesRaw: $0.musclesRaw) }
                .sorted { $0.definitionID.uuidString < $1.definitionID.uuidString },
            workouts: workouts.map(WorkoutRecord.init(workout:)),
            templates: templates.map(TemplateRecord.init(template:)),
            exerciseSetTargets: try context.fetch(FetchDescriptor<ExerciseSetTarget>())
                .map { ExerciseSetTargetRecord(workoutExerciseID: $0.workoutExerciseID, workoutID: $0.workoutID, targetSets: $0.targetSets) }
                .sorted { $0.workoutExerciseID.uuidString < $1.workoutExerciseID.uuidString },
            cardioActivities: activities.map {
                CardioActivityRecord(
                    id: $0.id,
                    name: $0.name,
                    normalizedName: $0.normalizedName,
                    equipmentRaw: $0.equipmentRaw,
                    musclesRaw: $0.musclesRaw,
                    createdAt: $0.createdAt
                )
            },
            cardioSessions: sessions.map(CardioSessionRecord.init(session:)),
            vo2MaxReadings: readings.map {
                VO2MaxRecord(id: $0.id, measuredAt: $0.measuredAt, value: $0.value, sourceRaw: $0.sourceRaw)
            },
            workoutTemplateUses: try context.fetch(FetchDescriptor<WorkoutTemplateUse>())
                .map { WorkoutTemplateUseRecord(workoutID: $0.workoutID, templateID: $0.templateID) }
                .sorted { $0.workoutID.uuidString < $1.workoutID.uuidString },
            exercisePrefills: try context.fetch(FetchDescriptor<ExercisePrefill>())
                .map {
                    ExercisePrefillRecord(
                        workoutExerciseID: $0.workoutExerciseID,
                        workoutID: $0.workoutID,
                        sourceWorkoutID: $0.sourceWorkoutID,
                        sourceDate: $0.sourceDate,
                        samplesData: $0.samplesData
                    )
                }
                .sorted { $0.workoutExerciseID.uuidString < $1.workoutExerciseID.uuidString },
            trainingPlans: try context.fetch(FetchDescriptor<TrainingPlan>())
                .map { TrainingPlanRecord(id: $0.id, configData: $0.configData, updatedAt: $0.updatedAt) }
                .sorted { $0.id.uuidString < $1.id.uuidString },
            overloadBumps: try context.fetch(FetchDescriptor<ExerciseOverloadBump>())
                .map {
                    OverloadBumpRecord(
                        workoutExerciseID: $0.workoutExerciseID,
                        workoutID: $0.workoutID,
                        kindRaw: $0.kindRaw,
                        setIndex: $0.setIndex,
                        amountKg: $0.amountKg
                    )
                }
                .sorted { $0.workoutExerciseID.uuidString < $1.workoutExerciseID.uuidString },
            exerciseKinds: try context.fetch(FetchDescriptor<ExerciseKindSetting>())
                .map { ExerciseKindRecord(definitionID: $0.definitionID, kindRaw: $0.kindRaw) }
                .sorted { $0.definitionID.uuidString < $1.definitionID.uuidString },
            healthBridge: healthBridge
        )
    }

    /// Sustituye TODO lo que hay en el almacén por el contenido de la copia y lo guarda.
    ///
    /// Valida la copia antes de tocar nada. Si algo falla a mitad, vuelve a dejar los datos
    /// que había y relanza el error: nunca deja el almacén vacío ni mezclado. No restaura
    /// `healthBridge` (vive fuera de SwiftData; ver `HealthBridgeStore.replaceState`).
    public func restore(into context: ModelContext) throws {
        try validate()
        let previous = try GymBackup.make(from: context)
        do {
            try replaceAll(in: context)
        } catch {
            context.rollback()
            do {
                try previous.replaceAll(in: context)
            } catch {
                context.rollback()
            }
            throw error
        }
    }

    /// Borra y guarda, y luego inserta y guarda. En dos pasos para que los registros con el
    /// mismo id que los borrados (restaurar sobre los mismos datos) no choquen con
    /// `@Attribute(.unique)`, que en un solo guardado los fusionaría.
    private func replaceAll(in context: ModelContext) throws {
        try Self.deleteEverything(in: context)
        try context.save()
        insertEverything(in: context)
        try context.save()
    }

    private static func deleteEverything(in context: ModelContext) throws {
        // Hijos antes que padres; las cascadas no estorban porque ya están borrados.
        try deleteAll(WorkoutSet.self, in: context)
        try deleteAll(WorkoutExercise.self, in: context)
        try deleteAll(Workout.self, in: context)
        try deleteAll(TemplateExercise.self, in: context)
        try deleteAll(WorkoutTemplate.self, in: context)
        try deleteAll(ExerciseMuscles.self, in: context)
        try deleteAll(ExerciseDefinition.self, in: context)
        try deleteAll(CardioSession.self, in: context)
        try deleteAll(CardioActivity.self, in: context)
        try deleteAll(VO2MaxReading.self, in: context)
        try deleteAll(ExerciseSetTarget.self, in: context)
        try deleteAll(WorkoutTemplateUse.self, in: context)
        try deleteAll(ExercisePrefill.self, in: context)
        try deleteAll(TrainingPlan.self, in: context)
        try deleteAll(ExerciseOverloadBump.self, in: context)
        try deleteAll(ExerciseKindSetting.self, in: context)
    }

    private static func deleteAll<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws {
        for object in try context.fetch(FetchDescriptor<T>()) {
            context.delete(object)
        }
    }

    // Los `init` de los modelos normalizan o calculan algunos campos; después se ponen los
    // valores guardados tal cual para que la restauración sea exacta.
    private func insertEverything(in context: ModelContext) {
        var definitions: [UUID: ExerciseDefinition] = [:]
        for record in exerciseDefinitions {
            let definition = ExerciseDefinition(id: record.id, name: record.name, createdAt: record.createdAt)
            definition.name = record.name
            definition.normalizedName = record.normalizedName
            context.insert(definition)
            definitions[record.id] = definition
        }
        for record in exerciseMuscles {
            let muscles = ExerciseMuscles(definitionID: record.definitionID, muscles: [])
            muscles.musclesRaw = record.musclesRaw
            context.insert(muscles)
        }

        for record in workouts {
            let workout = Workout(
                id: record.id,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                title: record.title,
                notes: record.notes,
                bodyWeightKg: record.bodyWeightKg
            )
            workout.intensityRaw = record.intensityRaw
            workout.estimatedActiveKcal = record.estimatedActiveKcal
            workout.healthKitWorkoutID = record.healthKitWorkoutID
            context.insert(workout)
            for exerciseRecord in record.exercises {
                let exercise = WorkoutExercise(id: exerciseRecord.id, orderIndex: exerciseRecord.orderIndex, notes: exerciseRecord.notes)
                workout.exercises.append(exercise)
                exercise.definition = exerciseRecord.definitionID.flatMap { definitions[$0] }
                for setRecord in exerciseRecord.sets {
                    let set = WorkoutSet(
                        id: setRecord.id,
                        orderIndex: setRecord.orderIndex,
                        weightKg: setRecord.weightKg,
                        reps: setRecord.reps
                    )
                    set.effortRaw = setRecord.effortRaw
                    set.sideRaw = setRecord.sideRaw
                    exercise.sets.append(set)
                }
            }
        }

        for record in templates {
            let template = WorkoutTemplate(id: record.id, name: record.name, createdAt: record.createdAt)
            template.lastUsedAt = record.lastUsedAt
            context.insert(template)
            for exerciseRecord in record.exercises {
                // `TemplateExercise` pide un ejercicio del catálogo; si ya no existe (la
                // plantilla lo recrea al usarse) basta uno temporal que no se inserta.
                let definition = definitions[exerciseRecord.definitionID]
                    ?? ExerciseDefinition(id: exerciseRecord.definitionID, name: exerciseRecord.exerciseName)
                let entry = TemplateExercise(id: exerciseRecord.id, orderIndex: exerciseRecord.orderIndex, definition: definition)
                entry.definitionID = exerciseRecord.definitionID
                entry.exerciseName = exerciseRecord.exerciseName
                entry.targetSets = exerciseRecord.targetSets
                template.exercises.append(entry)
            }
        }

        var activities: [UUID: CardioActivity] = [:]
        for record in cardioActivities {
            let activity = CardioActivity(id: record.id, name: record.name, equipment: .other, createdAt: record.createdAt)
            activity.name = record.name
            activity.normalizedName = record.normalizedName
            activity.equipmentRaw = record.equipmentRaw
            activity.musclesRaw = record.musclesRaw
            context.insert(activity)
            activities[record.id] = activity
        }
        for record in cardioSessions {
            let input = CardioSessionInput(
                date: record.performedAt,
                durationSeconds: record.durationSeconds,
                distanceKm: record.distanceKm,
                inclinePercent: record.inclinePercent,
                speedKmh: record.speedKmh,
                level: record.level,
                rpe: record.rpe,
                averageHeartRate: record.averageHeartRate,
                maxHeartRate: record.maxHeartRate,
                notes: record.notes
            )
            let session = CardioSession(id: record.id, input: input, createdAt: record.createdAt)
            session.gaitRaw = record.gaitRaw
            context.insert(session)
            session.activity = record.activityID.flatMap { activities[$0] }
        }
        for record in vo2MaxReadings {
            let reading = VO2MaxReading(id: record.id, measuredAt: record.measuredAt, value: record.value)
            reading.sourceRaw = record.sourceRaw
            context.insert(reading)
        }

        for record in exerciseSetTargets {
            context.insert(ExerciseSetTarget(workoutExerciseID: record.workoutExerciseID, workoutID: record.workoutID, targetSets: record.targetSets))
        }
        for record in workoutTemplateUses {
            context.insert(WorkoutTemplateUse(workoutID: record.workoutID, templateID: record.templateID))
        }
        for record in exercisePrefills {
            let prefill = ExercisePrefill(
                workoutExerciseID: record.workoutExerciseID,
                workoutID: record.workoutID,
                sourceWorkoutID: record.sourceWorkoutID,
                sourceDate: record.sourceDate,
                samples: []
            )
            prefill.samplesData = record.samplesData
            context.insert(prefill)
        }
        for record in trainingPlans {
            let plan = TrainingPlan(id: record.id, config: .empty(today: record.updatedAt, calendar: GymCalendar.make()), updatedAt: record.updatedAt)
            plan.configData = record.configData
            context.insert(plan)
        }
        for record in overloadBumps {
            let bump = ExerciseOverloadBump(workoutExerciseID: record.workoutExerciseID, workoutID: record.workoutID, bump: .addRep(setIndex: 0))
            bump.kindRaw = record.kindRaw
            bump.setIndex = record.setIndex
            bump.amountKg = record.amountKg
            context.insert(bump)
        }
        for record in exerciseKinds {
            let setting = ExerciseKindSetting(definitionID: record.definitionID, kind: .weightReps)
            setting.kindRaw = record.kindRaw
            context.insert(setting)
        }
    }
}

extension GymBackup.WorkoutRecord {
    init(workout: Workout) {
        self.init(
            id: workout.id,
            startedAt: workout.startedAt,
            endedAt: workout.endedAt,
            title: workout.title,
            notes: workout.notes,
            intensityRaw: workout.intensityRaw,
            bodyWeightKg: workout.bodyWeightKg,
            estimatedActiveKcal: workout.estimatedActiveKcal,
            healthKitWorkoutID: workout.healthKitWorkoutID,
            exercises: workout.exercises
                .sorted { ($0.orderIndex, $0.id.uuidString) < ($1.orderIndex, $1.id.uuidString) }
                .map { exercise in
                    GymBackup.WorkoutExerciseRecord(
                        id: exercise.id,
                        orderIndex: exercise.orderIndex,
                        notes: exercise.notes,
                        definitionID: exercise.definition?.id,
                        sets: exercise.sets
                            .sorted { ($0.orderIndex, $0.id.uuidString) < ($1.orderIndex, $1.id.uuidString) }
                            .map {
                                GymBackup.WorkoutSetRecord(
                                    id: $0.id,
                                    orderIndex: $0.orderIndex,
                                    weightKg: $0.weightKg,
                                    reps: $0.reps,
                                    effortRaw: $0.effortRaw,
                                    sideRaw: $0.sideRaw
                                )
                            }
                    )
                }
        )
    }
}

extension GymBackup.TemplateRecord {
    init(template: WorkoutTemplate) {
        self.init(
            id: template.id,
            name: template.name,
            createdAt: template.createdAt,
            lastUsedAt: template.lastUsedAt,
            exercises: template.exercises
                .sorted { ($0.orderIndex, $0.id.uuidString) < ($1.orderIndex, $1.id.uuidString) }
                .map {
                    GymBackup.TemplateExerciseRecord(
                        id: $0.id,
                        orderIndex: $0.orderIndex,
                        definitionID: $0.definitionID,
                        exerciseName: $0.exerciseName,
                        targetSets: $0.targetSets
                    )
                }
        )
    }
}

extension GymBackup.CardioSessionRecord {
    init(session: CardioSession) {
        self.init(
            id: session.id,
            activityID: session.activity?.id,
            performedAt: session.performedAt,
            durationSeconds: session.durationSeconds,
            distanceKm: session.distanceKm,
            gaitRaw: session.gaitRaw,
            inclinePercent: session.inclinePercent,
            speedKmh: session.speedKmh,
            level: session.level,
            rpe: session.rpe,
            averageHeartRate: session.averageHeartRate,
            maxHeartRate: session.maxHeartRate,
            notes: session.notes,
            createdAt: session.createdAt
        )
    }
}
