import Foundation

/// Cómo se mide un ejercicio. Se elige al crearlo; por defecto, repeticiones y peso.
///
/// Las series se guardan siempre en `WorkoutSet` (peso y repeticiones), y el tipo dice
/// qué significan esos dos números:
///
/// | Tipo           | `weightKg`                                   | `reps`        |
/// |----------------|----------------------------------------------|---------------|
/// | `weightReps`   | peso levantado                               | repeticiones  |
/// | `duration`     | sin uso (0)                                  | **segundos**  |
/// | `bodyweight`   | lastre (> 0), asistencia (< 0) o nada (0)    | repeticiones  |
///
/// Así un ejercicio por tiempo o de peso corporal no necesita columnas nuevas en las series
/// ya instaladas (esquema V1), y las series previstas, los valores sugeridos y los
/// borradores funcionan igual para todos los tipos. Por eso el tipo no se puede cambiar
/// una vez que el ejercicio tiene series: cambiaría el significado de las ya guardadas.
///
/// Se persiste por su `rawValue`: **no renombres los casos**.
public enum ExerciseKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case weightReps
    case duration
    case bodyweight

    public var id: String { rawValue }

    /// Nombre del selector al crear el ejercicio.
    public var displayName: String {
        switch self {
        case .weightReps: return "Repeticiones y peso"
        case .duration: return "Por tiempo"
        case .bodyweight: return "Peso corporal"
        }
    }

    /// Explicación corta bajo el selector.
    public var explanation: String {
        switch self {
        case .weightReps:
            return "Cada serie: kilos × repeticiones. Por ejemplo, press banca."
        case .duration:
            return "Cada serie: segundos aguantados. Por ejemplo, plancha."
        case .bodyweight:
            return "Cada serie: repeticiones con tu peso. Opcional: lastre en kilos (positivo) o asistencia de máquina o goma (negativo). Por ejemplo, dominadas."
        }
    }

    public var systemImage: String {
        switch self {
        case .weightReps: return "dumbbell"
        case .duration: return "stopwatch"
        case .bodyweight: return "figure.strengthtraining.functional"
        }
    }

    /// Lo que se sube en «+1 repetición» o en la sobrecarga sorpresa: 1 repetición o,
    /// en los ejercicios por tiempo, 5 segundos.
    public var repStep: Int {
        self == .duration ? 5 : 1
    }

    /// Tope para no seguir sumando repeticiones (o segundos) a una serie.
    public var maxRepsForProgression: Int {
        self == .duration ? 600 : 30
    }
}
