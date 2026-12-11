import Foundation

/// Incremento de sobrecarga progresiva que se aplica a los valores sugeridos de la sesión
/// anterior de una plantilla. Lo elige el usuario; por defecto, ninguno.
///
/// Se persiste por su `rawValue` (preferencia de la app), así que **no renombres los casos**.
public enum ProgressionStep: String, CaseIterable, Identifiable, Sendable {
    case none
    case oneRep
    case oneKg
    case twoAndHalfKg

    public var id: String { rawValue }

    /// Texto del selector.
    public var displayName: String {
        switch self {
        case .none: return "Igual que la última vez"
        case .oneRep: return "+1 repetición"
        case .oneKg: return "+1 kg"
        case .twoAndHalfKg: return "+2,5 kg"
        }
    }

    /// Etiqueta corta para el aviso de valores sugeridos (`nil` si no hay incremento).
    public var shortLabel: String? {
        switch self {
        case .none: return nil
        case .oneRep: return "+1 rep"
        case .oneKg: return "+1 kg"
        case .twoAndHalfKg: return "+2,5 kg"
        }
    }

    /// Etiqueta corta según el tipo de ejercicio: "+5 s" en los ejercicios por tiempo, y
    /// `nil` si el incremento no cambia nada en ese tipo (kilos en un ejercicio por tiempo).
    public func shortLabel(for kind: ExerciseKind) -> String? {
        guard kind == .duration else { return shortLabel }
        return self == .oneRep ? "+\(kind.repStep) s" : nil
    }

    /// Aplica el incremento a una serie.
    ///
    /// No toca los calentamientos (no son las series que se progresan), ni el peso de las
    /// series sin peso (peso corporal: subir kg no tiene sentido), ni las repeticiones de una
    /// serie sin repeticiones (no hay nada que repetir).
    ///
    /// Según el tipo de ejercicio (`ExerciseKind`):
    /// - Por tiempo, «+1 repetición» suma 5 segundos y los incrementos de kilos no cambian nada.
    /// - En peso corporal, los kilos suben el lastre o bajan la asistencia (sin pasar de 0:
    ///   quitar toda la asistencia no añade lastre); sin lastre ni asistencia no se toca.
    public func apply(to sample: SetSample) -> SetSample {
        guard sample.effort != .warmup else { return sample }
        var result = sample
        switch self {
        case .none:
            break
        case .oneRep:
            if sample.reps > 0 { result.reps += sample.kind.repStep }
        case .oneKg:
            result.weightKg = Self.addingWeight(1, to: sample)
        case .twoAndHalfKg:
            result.weightKg = Self.addingWeight(2.5, to: sample)
        }
        return result
    }

    /// Peso tras sumar `kg` con las reglas de cada tipo (ver `apply(to:)`).
    static func addingWeight(_ kg: Double, to sample: SetSample) -> Double {
        switch sample.kind {
        case .weightReps:
            return sample.weightKg > 0 ? sample.weightKg + kg : sample.weightKg
        case .duration:
            return sample.weightKg
        case .bodyweight:
            if sample.weightKg > 0 { return sample.weightKg + kg }
            if sample.weightKg < 0 { return min(0, sample.weightKg + kg) }
            return 0
        }
    }

    public func apply(to samples: [SetSample]) -> [SetSample] {
        samples.map(apply(to:))
    }
}

/// Empareja los ejercicios de un entrenamiento nuevo con los de la sesión anterior de la
/// misma rutina, para rellenar cada uno con lo que se hizo *en esa posición* y no con la
/// última vez que se hizo el ejercicio en cualquier entrenamiento.
public enum PlanMatching {
    /// - Parameters:
    ///   - planned: ejercicio (id del catálogo) de cada posición del entrenamiento nuevo.
    ///   - previous: ejercicio de cada posición de la sesión anterior.
    /// - Returns: para cada posición de `planned`, la posición de `previous` de la que se
    ///   copian los valores, o `nil` si no hay ninguna.
    ///
    /// Reglas, por prioridad:
    /// 1. La misma posición, si es el mismo ejercicio (rutina sin cambios).
    /// 2. Si no, la primera aparición aún libre del mismo ejercicio (la plantilla ganó o
    ///    perdió un ejercicio por delante y las posiciones se desplazaron).
    /// 3. Si no, nada: el ejercicio no estaba en la sesión anterior.
    /// Cada posición de `previous` se usa como mucho una vez.
    public static func match<ID: Hashable>(planned: [ID], previous: [ID]) -> [Int?] {
        var used = Set<Int>()
        var result = [Int?](repeating: nil, count: planned.count)
        for (index, id) in planned.enumerated() where previous.indices.contains(index) && previous[index] == id {
            result[index] = index
            used.insert(index)
        }
        for (index, id) in planned.enumerated() where result[index] == nil {
            if let other = previous.indices.first(where: { !used.contains($0) && previous[$0] == id }) {
                result[index] = other
                used.insert(other)
            }
        }
        return result
    }
}
