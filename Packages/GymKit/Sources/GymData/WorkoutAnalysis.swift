import Foundation
import SwiftData
import GymCore

// Puente entre los modelos SwiftData y el análisis puro de GymCore
// (estadísticas, récords y comparaciones).

extension WorkoutSet {
    /// La serie con el tipo de su ejercicio (una consulta; en bucles, `sample(kind:)`).
    public var sample: SetSample {
        sample(kind: exercise?.kind ?? .weightReps)
    }

    public func sample(kind: ExerciseKind) -> SetSample {
        SetSample(weightKg: weightKg, reps: reps, effort: effort, side: side, kind: kind)
    }
}

extension WorkoutExercise {
    /// Tipo del ejercicio (`ExerciseKind`); repeticiones y peso si no tiene definición.
    public var kind: ExerciseKind { definition?.kind ?? .weightReps }

    public var samples: [SetSample] { samples(kind: kind) }

    /// Series con un tipo ya conocido, para no consultarlo en cada ejercicio de un bucle.
    public func samples(kind: ExerciseKind) -> [SetSample] {
        orderedSets.map { $0.sample(kind: kind) }
    }

    /// Series con el tipo sacado de `kinds` (`ExerciseKindSetting.all(in:)`).
    public func samples(kinds: [UUID: ExerciseKind]) -> [SetSample] {
        samples(kind: definition.flatMap { kinds[$0.id] } ?? .weightReps)
    }

    public var stats: ExerciseSessionStats { ExerciseSessionStats(sets: samples) }

    /// Fecha del entrenamiento al que pertenece (para ordenar el historial).
    public var performedAt: Date? { workout?.startedAt }
}

extension Workout {
    /// Título para mostrar: el que haya puesto el usuario o "Entrenamiento".
    public var displayTitle: String {
        let cleaned = ExerciseName.clean(title)
        return cleaned.isEmpty ? "Entrenamiento" : cleaned
    }

    /// Tipos de ejercicio del contexto del entrenamiento (una sola consulta).
    var exerciseKinds: [UUID: ExerciseKind] {
        guard let modelContext else { return [:] }
        return (try? ExerciseKindSetting.all(in: modelContext)) ?? [:]
    }

    public var snapshot: WorkoutSnapshot {
        snapshot(kinds: exerciseKinds)
    }

    /// Como `snapshot`, con los tipos ya leídos (`ExerciseKindSetting.all(in:)`).
    public func snapshot(kinds: [UUID: ExerciseKind]) -> WorkoutSnapshot {
        WorkoutSnapshot(
            start: startedAt,
            duration: duration,
            activeKcal: estimatedActiveKcal,
            exercises: orderedExercises.map { exercise in
                WorkoutSnapshot.Exercise(
                    key: exercise.definition?.id.uuidString ?? "sin-definicion-\(exercise.id.uuidString)",
                    name: exercise.name,
                    sets: exercise.samples(kinds: kinds)
                )
            }
        )
    }

    /// Totales de todas las series (series efectivas, repeticiones, volumen).
    public var totals: ExerciseSessionStats { snapshot.totals }

    /// De `candidates`, el entrenamiento terminado anterior a este con más ejercicios en común.
    /// Con empate, el más reciente. `nil` si ninguno comparte ejercicios.
    public func mostSimilarPrevious(among candidates: [Workout]) -> Workout? {
        let previous = candidates
            .filter { $0 !== self && !$0.isInProgress && $0.startedAt < startedAt }
            .sorted { $0.startedAt > $1.startedAt }
        let kinds = exerciseKinds
        guard let index = snapshot(kinds: kinds).indexOfMostSimilar(in: previous.map { $0.snapshot(kinds: kinds) }) else { return nil }
        return previous[index]
    }
}

extension ExerciseDefinition {
    /// Apariciones de este ejercicio en entrenamientos terminados, de la más reciente a la más antigua.
    public var completedEntries: [WorkoutExercise] {
        entries
            .filter { $0.workout.map { !$0.isInProgress } ?? false }
            .sorted { ($0.performedAt ?? .distantPast) > ($1.performedAt ?? .distantPast) }
    }

    /// La última vez que se hizo este ejercicio (con alguna serie) en otro entrenamiento
    /// terminado anterior a `workout`. Sirve para mostrar "la última vez" mientras se entrena.
    public func previousEntry(before workout: Workout) -> WorkoutExercise? {
        completedEntries.first { entry in
            guard let other = entry.workout else { return false }
            return other !== workout && other.startedAt < workout.startedAt && !entry.sets.isEmpty
        }
    }

    public var records: ExerciseRecords {
        let kind = self.kind
        return ExerciseRecords(sessions: completedEntries.map { ExerciseSessionStats(sets: $0.samples(kind: kind)) })
    }

    /// Series efectivas de este ejercicio en entrenamientos terminados anteriores a
    /// `workout` (sin contar el propio `workout`): la marca que hay que batir.
    public func samples(before workout: Workout) -> [SetSample] {
        let kind = self.kind
        return completedEntries
            .filter { entry in
                guard let other = entry.workout else { return false }
                return other !== workout && other.startedAt < workout.startedAt
            }
            .flatMap { $0.samples(kind: kind) }
            .filter(\.isWorkingSet)
    }
}

extension Workout {
    /// Series efectivas de cada ejercicio con sus músculos, para `MuscleSetStats`.
    /// - Parameters:
    ///   - musclesByDefinition: `ExerciseMuscles.byDefinition(...)`.
    ///   - kinds: `ExerciseKindSetting.byDefinition(...)` (las series con asistencia solo
    ///     son efectivas sabiendo que el ejercicio es de peso corporal).
    public func muscleSetEntries(
        musclesByDefinition: [UUID: [MuscleGroup]],
        kinds: [UUID: ExerciseKind]
    ) -> [MuscleSetEntry] {
        orderedExercises.map { exercise in
            MuscleSetEntry(
                date: startedAt,
                exerciseKey: exercise.definition?.id.uuidString ?? "sin-definicion-\(exercise.id.uuidString)",
                exerciseName: exercise.name,
                muscles: exercise.definition.flatMap { musclesByDefinition[$0.id] } ?? [],
                workingSets: MuscleSetStats.pairedSetCount(exercise.samples(kinds: kinds))
            )
        }
    }
}

/// Récords que batió un ejercicio en un entrenamiento.
public struct ExerciseRecordsInWorkout: Identifiable {
    public let exercise: WorkoutExercise
    public let records: [PersonalRecord]

    public var id: UUID { exercise.id }
}

extension Workout {
    /// Récords batidos en este entrenamiento, por ejercicio y en su orden (para el resumen
    /// al terminar y el detalle). Cada ejercicio se compara con sus entrenamientos
    /// terminados anteriores; un ejercicio repetido en el entreno se junta.
    public func personalRecords() -> [ExerciseRecordsInWorkout] {
        var seen = Set<UUID>()
        var result: [ExerciseRecordsInWorkout] = []
        for exercise in orderedExercises {
            guard let definition = exercise.definition, seen.insert(definition.id).inserted else { continue }
            let kind = definition.kind
            let today = orderedExercises
                .filter { $0.definition?.id == definition.id }
                .flatMap { $0.samples(kind: kind) }
            let records = PersonalRecords.session(today, previous: definition.samples(before: self))
            if !records.isEmpty {
                result.append(ExerciseRecordsInWorkout(exercise: exercise, records: records))
            }
        }
        return result
    }
}
