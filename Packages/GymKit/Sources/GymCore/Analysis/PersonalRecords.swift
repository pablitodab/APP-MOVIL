import Foundation

/// Un récord personal batido por una serie: qué se mejoró y cuál era la marca anterior.
public struct PersonalRecord: Equatable, Sendable {
    public enum Metric: String, Sendable {
        /// Repeticiones y peso: mejor 1RM estimado (Epley).
        case estimatedOneRepMax
        /// Repeticiones y peso: más kilos en una serie.
        case heaviestWeight
        /// Por tiempo: serie más larga (segundos).
        case longestDuration
        /// Peso corporal: más repeticiones con esa carga o una más difícil (más lastre o
        /// menos asistencia).
        case mostReps
        /// Peso corporal: más lastre o menos asistencia.
        case heaviestLoad
    }

    public let metric: Metric
    /// Nueva marca: kg, segundos o repeticiones según `metric`.
    public let value: Double
    /// Marca anterior en la misma unidad.
    public let previous: Double
    /// La serie que lo bate.
    public let set: SetSample

    public init(metric: Metric, value: Double, previous: Double, set: SetSample) {
        self.metric = metric
        self.value = value
        self.previous = previous
        self.set = set
    }
}

/// Detección de récords personales al marcar una serie y en el resumen de un entrenamiento.
///
/// Reglas:
/// - Solo cuentan series efectivas (sin calentamientos ni series vacías).
/// - La primera vez que se hace un ejercicio no hay récord: no hay nada que batir, y
///   avisar de todo en el primer entreno sería ruido.
/// - Cada tipo de ejercicio tiene sus récords: 1RM estimado y peso máximo en repeticiones y
///   peso; tiempo máximo por tiempo; repeticiones (con esa carga o más difícil) y carga en
///   peso corporal.
public enum PersonalRecords {
    /// Margen para no dar récord por errores de redondeo.
    static let tolerance = 0.001

    /// Récords que bate `candidate` frente a las series anteriores del mismo ejercicio.
    /// - Parameter previous: todas las series anteriores (de otros entrenamientos y las ya
    ///   hechas hoy); las que no son efectivas se ignoran.
    public static func beaten(by candidate: SetSample, previous: [SetSample]) -> [PersonalRecord] {
        guard candidate.isWorkingSet else { return [] }
        let history = previous.filter { $0.isWorkingSet && $0.kind == candidate.kind }
        guard !history.isEmpty else { return [] }

        var records: [PersonalRecord] = []
        switch candidate.kind {
        case .weightReps:
            if let best = history.compactMap(\.estimatedOneRepMaxKg).max(),
               let value = candidate.estimatedOneRepMaxKg, value > best + tolerance {
                records.append(PersonalRecord(metric: .estimatedOneRepMax, value: value, previous: best, set: candidate))
            }
            if let best = history.map(\.weightKg).max(), best > 0, candidate.weightKg > best + tolerance {
                records.append(PersonalRecord(metric: .heaviestWeight, value: candidate.weightKg, previous: best, set: candidate))
            }
        case .duration:
            if let best = history.map(\.reps).max(), candidate.reps > best {
                records.append(PersonalRecord(metric: .longestDuration, value: Double(candidate.reps), previous: Double(best), set: candidate))
            }
        case .bodyweight:
            // Más repeticiones que nunca con esta carga o con una más difícil.
            let comparable = history.filter { $0.weightKg >= candidate.weightKg - tolerance }
            if let best = comparable.map(\.reps).max(), candidate.reps > best {
                records.append(PersonalRecord(metric: .mostReps, value: Double(candidate.reps), previous: Double(best), set: candidate))
            }
            if let best = history.map(\.weightKg).max(), candidate.weightKg > best + tolerance {
                records.append(PersonalRecord(metric: .heaviestLoad, value: candidate.weightKg, previous: best, set: candidate))
            }
        }
        return records
    }

    /// Récords batidos en un entrenamiento por un ejercicio: uno por métrica, con la mejor
    /// marca de hoy y la que había antes de empezar.
    /// - Parameters:
    ///   - sets: series de hoy, en orden.
    ///   - previous: series del ejercicio en entrenamientos anteriores.
    public static func session(_ sets: [SetSample], previous: [SetSample]) -> [PersonalRecord] {
        var history = previous
        var firstPrevious: [PersonalRecord.Metric: Double] = [:]
        var latest: [PersonalRecord.Metric: PersonalRecord] = [:]
        var order: [PersonalRecord.Metric] = []
        for set in sets {
            for record in beaten(by: set, previous: history) {
                if firstPrevious[record.metric] == nil {
                    firstPrevious[record.metric] = record.previous
                    order.append(record.metric)
                }
                latest[record.metric] = record
            }
            history.append(set)
        }
        return order.compactMap { metric in
            guard let record = latest[metric], let before = firstPrevious[metric] else { return nil }
            return PersonalRecord(metric: metric, value: record.value, previous: before, set: record.set)
        }
    }
}
