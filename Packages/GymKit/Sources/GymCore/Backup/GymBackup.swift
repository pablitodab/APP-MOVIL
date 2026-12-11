import Foundation

// Copia de seguridad completa de GymTracker en JSON.
//
// La app guarda los datos solo en el iPhone (SwiftData, sin iCloud: la firma gratuita no
// tiene entitlements). Esta copia es el formato que se exporta a Archivos/OneDrive y que se
// vuelve a importar para restaurar. Aquí solo están los registros (un struct por modelo de
// SwiftData) y la validación, sin SwiftData, para poder testearlo en Linux. El volcado y la
// restauración del almacén están en GymData (`GymBackup+Store.swift`).
//
// Reglas del formato:
// - `formatVersion` sube solo si un cambio impide que una versión anterior de la app lo lea
//   bien. Añadir campos opcionales o listas nuevas NO la sube: las listas ausentes se leen
//   vacías y los campos opcionales ausentes, `nil`.
// - Los `...Raw` guardan el valor persistido tal cual (no se renombran nunca).
// - Fechas en ISO 8601 UTC con milisegundos (`BackupDateCoding`).

/// Copia de todos los datos de la app.
public struct GymBackup: Codable, Equatable, Sendable {
    /// Identifica el archivo como copia de GymTracker.
    public static let formatName = "gymtracker-backup"
    /// Versión del formato que escribe esta versión de la app.
    public static let currentFormatVersion = 1

    public var format: String
    public var formatVersion: Int
    /// Versión del esquema de SwiftData de la app que la exportó (informativo).
    public var schemaVersion: String
    public var exportedAt: Date
    /// Versión y build de la app que la exportó (informativo).
    public var appVersion: String?

    public var exerciseDefinitions: [ExerciseDefinitionRecord]
    public var exerciseMuscles: [ExerciseMusclesRecord]
    /// Con sus ejercicios y series anidados.
    public var workouts: [WorkoutRecord]
    /// Con sus ejercicios anidados.
    public var templates: [TemplateRecord]
    public var exerciseSetTargets: [ExerciseSetTargetRecord]
    public var cardioActivities: [CardioActivityRecord]
    public var cardioSessions: [CardioSessionRecord]
    public var vo2MaxReadings: [VO2MaxRecord]
    public var workoutTemplateUses: [WorkoutTemplateUseRecord]
    public var exercisePrefills: [ExercisePrefillRecord]
    public var trainingPlans: [TrainingPlanRecord]
    public var overloadBumps: [OverloadBumpRecord]
    /// Tipo de los ejercicios que no son de repeticiones y peso (esquema V8). Una copia
    /// anterior no lo tiene: todos sus ejercicios son de repeticiones y peso.
    public var exerciseKinds: [ExerciseKindRecord]
    /// Datos recibidos de Salud con Atajos (`HealthBridge.json`). `nil` si no se incluyeron.
    public var healthBridge: HealthBridgeState?

    public init(
        exportedAt: Date,
        schemaVersion: String,
        appVersion: String? = nil,
        exerciseDefinitions: [ExerciseDefinitionRecord] = [],
        exerciseMuscles: [ExerciseMusclesRecord] = [],
        workouts: [WorkoutRecord] = [],
        templates: [TemplateRecord] = [],
        exerciseSetTargets: [ExerciseSetTargetRecord] = [],
        cardioActivities: [CardioActivityRecord] = [],
        cardioSessions: [CardioSessionRecord] = [],
        vo2MaxReadings: [VO2MaxRecord] = [],
        workoutTemplateUses: [WorkoutTemplateUseRecord] = [],
        exercisePrefills: [ExercisePrefillRecord] = [],
        trainingPlans: [TrainingPlanRecord] = [],
        overloadBumps: [OverloadBumpRecord] = [],
        exerciseKinds: [ExerciseKindRecord] = [],
        healthBridge: HealthBridgeState? = nil
    ) {
        self.format = Self.formatName
        self.formatVersion = Self.currentFormatVersion
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.exerciseDefinitions = exerciseDefinitions
        self.exerciseMuscles = exerciseMuscles
        self.workouts = workouts
        self.templates = templates
        self.exerciseSetTargets = exerciseSetTargets
        self.cardioActivities = cardioActivities
        self.cardioSessions = cardioSessions
        self.vo2MaxReadings = vo2MaxReadings
        self.workoutTemplateUses = workoutTemplateUses
        self.exercisePrefills = exercisePrefills
        self.trainingPlans = trainingPlans
        self.overloadBumps = overloadBumps
        self.exerciseKinds = exerciseKinds
        self.healthBridge = healthBridge
    }

    private enum CodingKeys: String, CodingKey {
        case format, formatVersion, schemaVersion, exportedAt, appVersion
        case exerciseDefinitions, exerciseMuscles, workouts, templates, exerciseSetTargets
        case cardioActivities, cardioSessions, vo2MaxReadings, workoutTemplateUses
        case exercisePrefills, trainingPlans, overloadBumps, exerciseKinds, healthBridge
    }

    // Tolerante con listas ausentes: una copia de una versión anterior (sin las listas que
    // se añadan después) se sigue leyendo. La cabecera sí es obligatoria.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        formatVersion = try c.decode(Int.self, forKey: .formatVersion)
        schemaVersion = try c.decodeIfPresent(String.self, forKey: .schemaVersion) ?? ""
        exportedAt = try c.decode(Date.self, forKey: .exportedAt)
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion)
        exerciseDefinitions = try c.decodeIfPresent([ExerciseDefinitionRecord].self, forKey: .exerciseDefinitions) ?? []
        exerciseMuscles = try c.decodeIfPresent([ExerciseMusclesRecord].self, forKey: .exerciseMuscles) ?? []
        workouts = try c.decodeIfPresent([WorkoutRecord].self, forKey: .workouts) ?? []
        templates = try c.decodeIfPresent([TemplateRecord].self, forKey: .templates) ?? []
        exerciseSetTargets = try c.decodeIfPresent([ExerciseSetTargetRecord].self, forKey: .exerciseSetTargets) ?? []
        cardioActivities = try c.decodeIfPresent([CardioActivityRecord].self, forKey: .cardioActivities) ?? []
        cardioSessions = try c.decodeIfPresent([CardioSessionRecord].self, forKey: .cardioSessions) ?? []
        vo2MaxReadings = try c.decodeIfPresent([VO2MaxRecord].self, forKey: .vo2MaxReadings) ?? []
        workoutTemplateUses = try c.decodeIfPresent([WorkoutTemplateUseRecord].self, forKey: .workoutTemplateUses) ?? []
        exercisePrefills = try c.decodeIfPresent([ExercisePrefillRecord].self, forKey: .exercisePrefills) ?? []
        trainingPlans = try c.decodeIfPresent([TrainingPlanRecord].self, forKey: .trainingPlans) ?? []
        overloadBumps = try c.decodeIfPresent([OverloadBumpRecord].self, forKey: .overloadBumps) ?? []
        exerciseKinds = try c.decodeIfPresent([ExerciseKindRecord].self, forKey: .exerciseKinds) ?? []
        healthBridge = try c.decodeIfPresent(HealthBridgeState.self, forKey: .healthBridge)
    }
}

// MARK: - Registros (uno por modelo de SwiftData)

extension GymBackup {
    public struct ExerciseDefinitionRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var normalizedName: String
        public var createdAt: Date

        public init(id: UUID, name: String, normalizedName: String, createdAt: Date) {
            self.id = id
            self.name = name
            self.normalizedName = normalizedName
            self.createdAt = createdAt
        }
    }

    public struct ExerciseMusclesRecord: Codable, Equatable, Sendable {
        public var definitionID: UUID
        public var musclesRaw: String

        public init(definitionID: UUID, musclesRaw: String) {
            self.definitionID = definitionID
            self.musclesRaw = musclesRaw
        }
    }

    public struct WorkoutRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var startedAt: Date
        public var endedAt: Date?
        public var title: String
        public var notes: String
        public var intensityRaw: String
        public var bodyWeightKg: Double?
        public var estimatedActiveKcal: Double?
        public var healthKitWorkoutID: UUID?
        public var exercises: [WorkoutExerciseRecord]

        public init(
            id: UUID,
            startedAt: Date,
            endedAt: Date?,
            title: String,
            notes: String,
            intensityRaw: String,
            bodyWeightKg: Double?,
            estimatedActiveKcal: Double?,
            healthKitWorkoutID: UUID?,
            exercises: [WorkoutExerciseRecord]
        ) {
            self.id = id
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.title = title
            self.notes = notes
            self.intensityRaw = intensityRaw
            self.bodyWeightKg = bodyWeightKg
            self.estimatedActiveKcal = estimatedActiveKcal
            self.healthKitWorkoutID = healthKitWorkoutID
            self.exercises = exercises
        }
    }

    public struct WorkoutExerciseRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var orderIndex: Int
        public var notes: String
        /// `ExerciseDefinition.id`; `nil` si el ejercicio no tiene definición.
        public var definitionID: UUID?
        public var sets: [WorkoutSetRecord]

        public init(id: UUID, orderIndex: Int, notes: String, definitionID: UUID?, sets: [WorkoutSetRecord]) {
            self.id = id
            self.orderIndex = orderIndex
            self.notes = notes
            self.definitionID = definitionID
            self.sets = sets
        }
    }

    public struct WorkoutSetRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var orderIndex: Int
        public var weightKg: Double
        public var reps: Int
        public var effortRaw: String
        public var sideRaw: String

        public init(id: UUID, orderIndex: Int, weightKg: Double, reps: Int, effortRaw: String, sideRaw: String) {
            self.id = id
            self.orderIndex = orderIndex
            self.weightKg = weightKg
            self.reps = reps
            self.effortRaw = effortRaw
            self.sideRaw = sideRaw
        }
    }

    public struct TemplateRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var createdAt: Date
        public var lastUsedAt: Date?
        public var exercises: [TemplateExerciseRecord]

        public init(id: UUID, name: String, createdAt: Date, lastUsedAt: Date?, exercises: [TemplateExerciseRecord]) {
            self.id = id
            self.name = name
            self.createdAt = createdAt
            self.lastUsedAt = lastUsedAt
            self.exercises = exercises
        }
    }

    public struct TemplateExerciseRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var orderIndex: Int
        /// Puede apuntar a un ejercicio ya borrado: la app lo vuelve a crear con `exerciseName`.
        public var definitionID: UUID
        public var exerciseName: String
        public var targetSets: Int

        public init(id: UUID, orderIndex: Int, definitionID: UUID, exerciseName: String, targetSets: Int) {
            self.id = id
            self.orderIndex = orderIndex
            self.definitionID = definitionID
            self.exerciseName = exerciseName
            self.targetSets = targetSets
        }
    }

    public struct ExerciseSetTargetRecord: Codable, Equatable, Sendable {
        public var workoutExerciseID: UUID
        public var workoutID: UUID
        public var targetSets: Int

        public init(workoutExerciseID: UUID, workoutID: UUID, targetSets: Int) {
            self.workoutExerciseID = workoutExerciseID
            self.workoutID = workoutID
            self.targetSets = targetSets
        }
    }

    public struct CardioActivityRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var normalizedName: String
        public var equipmentRaw: String
        public var musclesRaw: String
        public var createdAt: Date

        public init(id: UUID, name: String, normalizedName: String, equipmentRaw: String, musclesRaw: String, createdAt: Date) {
            self.id = id
            self.name = name
            self.normalizedName = normalizedName
            self.equipmentRaw = equipmentRaw
            self.musclesRaw = musclesRaw
            self.createdAt = createdAt
        }
    }

    public struct CardioSessionRecord: Codable, Equatable, Sendable {
        public var id: UUID
        /// `CardioActivity.id`; `nil` si la sesión no tiene tipo.
        public var activityID: UUID?
        public var performedAt: Date
        public var durationSeconds: Double
        public var distanceKm: Double?
        public var gaitRaw: String
        public var inclinePercent: Double?
        public var speedKmh: Double?
        public var level: Double?
        public var rpe: Int?
        public var averageHeartRate: Int?
        public var maxHeartRate: Int?
        public var notes: String
        public var createdAt: Date

        public init(
            id: UUID,
            activityID: UUID?,
            performedAt: Date,
            durationSeconds: Double,
            distanceKm: Double?,
            gaitRaw: String,
            inclinePercent: Double?,
            speedKmh: Double?,
            level: Double?,
            rpe: Int?,
            averageHeartRate: Int?,
            maxHeartRate: Int?,
            notes: String,
            createdAt: Date
        ) {
            self.id = id
            self.activityID = activityID
            self.performedAt = performedAt
            self.durationSeconds = durationSeconds
            self.distanceKm = distanceKm
            self.gaitRaw = gaitRaw
            self.inclinePercent = inclinePercent
            self.speedKmh = speedKmh
            self.level = level
            self.rpe = rpe
            self.averageHeartRate = averageHeartRate
            self.maxHeartRate = maxHeartRate
            self.notes = notes
            self.createdAt = createdAt
        }
    }

    public struct VO2MaxRecord: Codable, Equatable, Sendable {
        public var id: UUID
        public var measuredAt: Date
        public var value: Double
        public var sourceRaw: String

        public init(id: UUID, measuredAt: Date, value: Double, sourceRaw: String) {
            self.id = id
            self.measuredAt = measuredAt
            self.value = value
            self.sourceRaw = sourceRaw
        }
    }

    public struct WorkoutTemplateUseRecord: Codable, Equatable, Sendable {
        public var workoutID: UUID
        public var templateID: UUID

        public init(workoutID: UUID, templateID: UUID) {
            self.workoutID = workoutID
            self.templateID = templateID
        }
    }

    public struct ExercisePrefillRecord: Codable, Equatable, Sendable {
        public var workoutExerciseID: UUID
        public var workoutID: UUID
        public var sourceWorkoutID: UUID
        public var sourceDate: Date
        /// `[SetSample]` en JSON, tal cual lo guarda el modelo (base64 en la copia).
        public var samplesData: Data

        public init(workoutExerciseID: UUID, workoutID: UUID, sourceWorkoutID: UUID, sourceDate: Date, samplesData: Data) {
            self.workoutExerciseID = workoutExerciseID
            self.workoutID = workoutID
            self.sourceWorkoutID = sourceWorkoutID
            self.sourceDate = sourceDate
            self.samplesData = samplesData
        }
    }

    public struct TrainingPlanRecord: Codable, Equatable, Sendable {
        public var id: UUID
        /// `TrainingPlanConfig` en JSON, tal cual lo guarda el modelo (base64 en la copia).
        public var configData: Data
        public var updatedAt: Date

        public init(id: UUID, configData: Data, updatedAt: Date) {
            self.id = id
            self.configData = configData
            self.updatedAt = updatedAt
        }
    }

    public struct OverloadBumpRecord: Codable, Equatable, Sendable {
        public var workoutExerciseID: UUID
        public var workoutID: UUID
        public var kindRaw: String
        public var setIndex: Int
        public var amountKg: Double

        public init(workoutExerciseID: UUID, workoutID: UUID, kindRaw: String, setIndex: Int, amountKg: Double) {
            self.workoutExerciseID = workoutExerciseID
            self.workoutID = workoutID
            self.kindRaw = kindRaw
            self.setIndex = setIndex
            self.amountKg = amountKg
        }
    }

    /// `ExerciseKindSetting` (V8). `kindRaw` es `ExerciseKind.rawValue`.
    public struct ExerciseKindRecord: Codable, Equatable, Sendable {
        public var definitionID: UUID
        public var kindRaw: String

        public init(definitionID: UUID, kindRaw: String) {
            self.definitionID = definitionID
            self.kindRaw = kindRaw
        }
    }
}

// MARK: - Resumen

extension GymBackup {
    /// Lo que contiene la copia, para enseñarlo antes de restaurar.
    public struct Summary: Equatable, Sendable {
        public var finishedWorkouts: Int
        public var inProgressWorkouts: Int
        public var sets: Int
        public var exercises: Int
        public var templates: Int
        public var cardioSessions: Int
        public var vo2MaxReadings: Int
        public var healthDays: Int
        public var firstWorkout: Date?
        public var lastWorkout: Date?
    }

    public var summary: Summary {
        let finished = workouts.filter { $0.endedAt != nil }
        let starts = finished.map(\.startedAt)
        return Summary(
            finishedWorkouts: finished.count,
            inProgressWorkouts: workouts.count - finished.count,
            sets: workouts.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } },
            exercises: exerciseDefinitions.count,
            templates: templates.count,
            cardioSessions: cardioSessions.count,
            vo2MaxReadings: vo2MaxReadings.count,
            healthDays: healthBridge?.days.count ?? 0,
            firstWorkout: starts.min(),
            lastWorkout: starts.max()
        )
    }
}

// MARK: - Validación

public enum GymBackupError: Error, Equatable, LocalizedError, Sendable {
    /// El archivo no es JSON o no tiene la forma de una copia.
    case unreadable(String)
    case notABackup
    /// Copia hecha con una versión más nueva de la app.
    case newerFormat(Int)
    /// Dos registros del mismo tipo con el mismo id: el archivo está dañado o editado a mano.
    case duplicateID(kind: String, id: UUID)
    /// Un registro apunta a otro que no está en la copia.
    case missingReference(kind: String, id: UUID)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let detail):
            return "El archivo no se puede leer como copia de GymTracker (\(detail))."
        case .notABackup:
            return "Este archivo no es una copia de seguridad de GymTracker."
        case .newerFormat(let version):
            return "La copia es de una versión más nueva de GymTracker (formato \(version)). Instala la última versión de la app y vuelve a intentarlo."
        case .duplicateID(let kind, let id):
            return "La copia está dañada: hay dos \(kind) con el mismo identificador (\(id.uuidString)). No se ha cambiado nada."
        case .missingReference(let kind, let id):
            return "La copia está dañada: falta \(kind) (\(id.uuidString)). No se ha cambiado nada."
        }
    }
}

extension GymBackup {
    /// Comprueba que la copia se puede restaurar sin perder ni mezclar datos. Se llama
    /// antes de tocar el almacén: si falla, no se cambia nada.
    public func validate() throws {
        guard format == Self.formatName else { throw GymBackupError.notABackup }
        guard formatVersion >= 1 else { throw GymBackupError.notABackup }
        guard formatVersion <= Self.currentFormatVersion else { throw GymBackupError.newerFormat(formatVersion) }

        let definitionIDs = try Self.uniqueIDs(exerciseDefinitions.map(\.id), kind: "ejercicios")
        _ = try Self.uniqueIDs(exerciseMuscles.map(\.definitionID), kind: "músculos de ejercicio")
        _ = try Self.uniqueIDs(workouts.map(\.id), kind: "entrenamientos")
        let workoutExercises = workouts.flatMap(\.exercises)
        _ = try Self.uniqueIDs(workoutExercises.map(\.id), kind: "ejercicios de entrenamiento")
        _ = try Self.uniqueIDs(workoutExercises.flatMap(\.sets).map(\.id), kind: "series")
        _ = try Self.uniqueIDs(templates.map(\.id), kind: "plantillas")
        _ = try Self.uniqueIDs(templates.flatMap(\.exercises).map(\.id), kind: "ejercicios de plantilla")
        _ = try Self.uniqueIDs(exerciseSetTargets.map(\.workoutExerciseID), kind: "series previstas")
        let activityIDs = try Self.uniqueIDs(cardioActivities.map(\.id), kind: "tipos de cardio")
        _ = try Self.uniqueIDs(cardioSessions.map(\.id), kind: "sesiones de cardio")
        _ = try Self.uniqueIDs(vo2MaxReadings.map(\.id), kind: "lecturas de VO2max")
        _ = try Self.uniqueIDs(workoutTemplateUses.map(\.workoutID), kind: "vínculos de plantilla")
        _ = try Self.uniqueIDs(exercisePrefills.map(\.workoutExerciseID), kind: "valores sugeridos")
        _ = try Self.uniqueIDs(trainingPlans.map(\.id), kind: "planes")
        _ = try Self.uniqueIDs(overloadBumps.map(\.workoutExerciseID), kind: "subidas sorpresa")
        _ = try Self.uniqueIDs(exerciseKinds.map(\.definitionID), kind: "tipos de ejercicio")

        // Solo las relaciones de SwiftData necesitan el otro registro. Los modelos enlazados
        // por id (plantillas, músculos, plan...) ya toleran que el otro no exista.
        for exercise in workoutExercises {
            if let id = exercise.definitionID, !definitionIDs.contains(id) {
                throw GymBackupError.missingReference(kind: "el ejercicio de un entrenamiento", id: id)
            }
        }
        for session in cardioSessions {
            if let id = session.activityID, !activityIDs.contains(id) {
                throw GymBackupError.missingReference(kind: "el tipo de una sesión de cardio", id: id)
            }
        }
    }

    private static func uniqueIDs(_ ids: [UUID], kind: String) throws -> Set<UUID> {
        var seen = Set<UUID>()
        for id in ids where !seen.insert(id).inserted {
            throw GymBackupError.duplicateID(kind: kind, id: id)
        }
        return seen
    }
}

// MARK: - JSON

extension GymBackup {
    /// JSON legible y estable (claves ordenadas): dos copias de los mismos datos son iguales.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(BackupDateCoding.string(from: date))
        }
        return try encoder.encode(self)
    }

    /// Lee y valida una copia. Lanza `GymBackupError` con un mensaje para el usuario.
    public static func decode(_ data: Data) throws -> GymBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = BackupDateCoding.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Fecha no válida: \(text)")
            }
            return date
        }
        // Antes que nada, la cabecera: un JSON cualquiera debe decir «no es una copia», no
        // un error de decodificación.
        struct Header: Decodable {
            var format: String?
            var formatVersion: Int?
        }
        let header: Header
        do {
            header = try decoder.decode(Header.self, from: data)
        } catch {
            throw GymBackupError.unreadable("no es JSON válido")
        }
        guard header.format == formatName, let version = header.formatVersion else {
            throw GymBackupError.notABackup
        }
        guard version <= currentFormatVersion else { throw GymBackupError.newerFormat(version) }

        let backup: GymBackup
        do {
            backup = try decoder.decode(GymBackup.self, from: data)
        } catch let error as DecodingError {
            throw GymBackupError.unreadable(Self.describe(error))
        }
        try backup.validate()
        return backup
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context):
            return "falta «\(key.stringValue)» en \(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            return "dato no válido en \(path(context))"
        @unknown default:
            return "formato no válido"
        }
    }
}

/// Fechas de la copia: ISO 8601 en UTC con milisegundos ("2026-12-11T19:25:35.123Z").
///
/// Se redondea al milisegundo y se vuelve a leer exactamente igual, así que exportar una
/// copia restaurada da el mismo archivo.
public enum BackupDateCoding {
    public static func string(from date: Date) -> String {
        let totalMs = (date.timeIntervalSince1970 * 1000).rounded()
        let seconds = (totalMs / 1000).rounded(.down)
        let ms = Int(totalMs - seconds * 1000)
        let base = Date(timeIntervalSince1970: seconds).formatted(
            Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: "UTC")!)
        )
        let padded = String(repeating: "0", count: 3 - String(ms).count) + String(ms)
        return "\(base.dropLast()).\(padded)Z"
    }

    public static func date(from text: String) -> Date? {
        guard text.hasSuffix("Z") else { return nil }
        var base = String(text.dropLast())
        var ms = 0
        if let dot = base.lastIndex(of: ".") {
            let fraction = base[base.index(after: dot)...]
            guard (1...3).contains(fraction.count), fraction.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(fraction) else { return nil }
            ms = value * [100, 10, 1][fraction.count - 1]
            base = String(base[..<dot])
        }
        guard let whole = try? Date("\(base)Z", strategy: Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: "UTC")!)) else {
            return nil
        }
        return Date(timeIntervalSince1970: whole.timeIntervalSince1970 + Double(ms) / 1000)
    }
}
