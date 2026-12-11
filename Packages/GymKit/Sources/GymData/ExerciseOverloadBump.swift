import Foundation
import SwiftData
import GymCore

/// Subida sorpresa (`OverloadBump`) que se aplica a los valores sugeridos de un ejercicio
/// del entrenamiento en curso. Hay como mucho una por entrenamiento.
///
/// Como `ExercisePrefill`, solo vale para el entrenamiento en curso (`Workout.start` borra
/// las anteriores) y no se guarda en el historial: si el usuario no hace la subida, la
/// siguiente sesión se rellena con lo que hizo de verdad.
@Model
public final class ExerciseOverloadBump {
    @Attribute(.unique) public var workoutExerciseID: UUID
    public var workoutID: UUID
    /// "rep" o "weight". Se persiste: **no renombrar**.
    public var kindRaw: String
    /// Posición de la serie (solo "rep").
    public var setIndex: Int
    /// Kilos que se suman (solo "weight").
    public var amountKg: Double

    public init(workoutExerciseID: UUID, workoutID: UUID, bump: OverloadBump) {
        self.workoutExerciseID = workoutExerciseID
        self.workoutID = workoutID
        switch bump {
        case .addRep(let index):
            kindRaw = "rep"
            setIndex = index
            amountKg = 0
        case .addWeight(let kg):
            kindRaw = "weight"
            setIndex = 0
            amountKg = kg
        }
    }

    /// La subida guardada; `nil` si el tipo no se reconoce.
    public var bump: OverloadBump? {
        switch kindRaw {
        case "rep": return .addRep(setIndex: setIndex)
        case "weight": return .addWeight(kg: amountKg)
        default: return nil
        }
    }

    static func deleteAll(in context: ModelContext) throws {
        for bump in try context.fetch(FetchDescriptor<ExerciseOverloadBump>()) {
            context.delete(bump)
        }
    }
}
