import Foundation

/// Subida que se aplica, sin avisar, a los valores sugeridos de un ejercicio (sobrecarga
/// progresiva "sorpresa"). Se aplica sobre las series de la sesión anterior, en el mismo
/// orden en que se rellenan las pendientes.
public enum OverloadBump: Equatable, Sendable {
    /// +1 repetición en la serie de esa posición (+5 segundos si el ejercicio es por tiempo).
    case addRep(setIndex: Int)
    /// +kg en todas las series efectivas con peso (en peso corporal: más lastre o menos
    /// asistencia, ver `ProgressionStep.addingWeight`).
    case addWeight(kg: Double)

    /// Aplica la subida. Los calentamientos y las series sin peso (peso corporal) no suben de
    /// peso; una posición que no existe no cambia nada.
    public func apply(to samples: [SetSample]) -> [SetSample] {
        var result = samples
        switch self {
        case .addRep(let index):
            guard result.indices.contains(index), result[index].effort != .warmup, result[index].reps > 0 else { return samples }
            result[index].reps += result[index].kind.repStep
        case .addWeight(let kg):
            for index in result.indices where result[index].effort != .warmup {
                result[index].weightKg = ProgressionStep.addingWeight(kg, to: result[index])
            }
        }
        return result
    }
}

/// Elige qué subir en un ejercicio y en cuál de los ejercicios del entrenamiento.
///
/// Regla (decidida con el usuario, 30-nov):
/// - Por defecto, +1 repetición en una serie: la efectiva con menos repeticiones (si hay
///   empate, la primera), para ir igualando todas hacia arriba.
/// - Si en las dos últimas sesiones de la rutina hizo al menos `repTarget` repeticiones en
///   todas las series con su peso máximo, y ese peso no cambió, +`weightStepKg` en su lugar.
/// - Sin series efectivas, o con `maxReps` o más en la serie que tocaría, no se sube nada.
///
/// Por tipo de ejercicio (`ExerciseKind`): por tiempo nunca se sube de peso, la repetición
/// es +5 segundos y el tope son 600 s; en peso corporal la subida de peso solo se plantea
/// con lastre o asistencia (más lastre o 2,5 kg menos de asistencia).
public enum SurpriseOverload {
    public static let repTarget = 10
    public static let sessionsAtTarget = 2
    public static let weightStepKg = 2.5
    /// Tope para no seguir sumando repeticiones a algo que ya es de resistencia (en los
    /// ejercicios por tiempo, `ExerciseKind.maxRepsForProgression`).
    public static let maxReps = ExerciseKind.weightReps.maxRepsForProgression

    /// - Parameter history: series del ejercicio en las sesiones anteriores de la rutina,
    ///   de la más reciente a la más antigua. La primera es la base de los valores sugeridos.
    public static func bump(history: [[SetSample]]) -> OverloadBump? {
        guard let latest = history.first else { return nil }
        let working = latest.enumerated().filter { $0.element.isWorkingSet }
        guard !working.isEmpty else { return nil }

        let kind = working[0].element.kind
        if kind != .duration, let top = topWeight(latest), kind == .bodyweight ? top != 0 : top > 0,
           history.count >= sessionsAtTarget,
           history.prefix(sessionsAtTarget).allSatisfy({ reachedTarget($0, atWeight: top) }) {
            return .addWeight(kg: weightStepKg)
        }

        guard let lowest = working.min(by: { $0.element.reps < $1.element.reps }),
              lowest.element.reps < kind.maxRepsForProgression else { return nil }
        return .addRep(setIndex: lowest.offset)
    }

    /// Elige al azar uno de los ejercicios que tienen subida posible.
    /// - Returns: su posición en `bumps` y la subida, o `nil` si ninguno la tiene.
    public static func pick<G: RandomNumberGenerator>(
        from bumps: [OverloadBump?],
        using generator: inout G
    ) -> (index: Int, bump: OverloadBump)? {
        let candidates = bumps.indices.filter { bumps[$0] != nil }
        guard let index = candidates.randomElement(using: &generator), let bump = bumps[index] else { return nil }
        return (index, bump)
    }

    /// Peso más alto de las series efectivas.
    static func topWeight(_ samples: [SetSample]) -> Double? {
        samples.filter(\.isWorkingSet).map(\.weightKg).max()
    }

    /// El peso máximo de la sesión es `weight` y todas sus series con ese peso llegan a `repTarget`.
    static func reachedTarget(_ samples: [SetSample], atWeight weight: Double) -> Bool {
        guard let top = topWeight(samples), abs(top - weight) < 0.01 else { return false }
        return samples
            .filter { $0.isWorkingSet && abs($0.weightKg - weight) < 0.01 }
            .allSatisfy { $0.reps >= repTarget }
    }
}
