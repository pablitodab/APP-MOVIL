import Foundation

/// Una serie reducida a lo necesario para calcular estadísticas, sin depender de SwiftData.
///
/// `kind` dice qué significan `weightKg` y `reps` (ver `ExerciseKind`): en los ejercicios
/// por tiempo `reps` son segundos y en los de peso corporal `weightKg` es el lastre
/// (positivo) o la asistencia (negativo).
public struct SetSample: Equatable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var effort: SetEffort
    public var side: BodySide
    public var kind: ExerciseKind

    public init(
        weightKg: Double,
        reps: Int,
        effort: SetEffort = .normal,
        side: BodySide = .bilateral,
        kind: ExerciseKind = .weightReps
    ) {
        self.weightKg = weightKg
        self.reps = reps
        self.effort = effort
        self.side = side
        self.kind = kind
    }

    /// Segundos de una serie por tiempo; `nil` en los demás tipos.
    public var durationSeconds: Int? {
        kind == .duration ? reps : nil
    }

    /// Serie efectiva: no es calentamiento, tiene repeticiones (o segundos) y un peso válido
    /// (0 = sin peso; en peso corporal, negativo = asistencia).
    public var isWorkingSet: Bool {
        guard effort.countsTowardVolume, reps > 0, weightKg.isFinite else { return false }
        return kind == .bodyweight || weightKg >= 0
    }

    /// kg × reps de las series efectivas; 0 en el resto.
    ///
    /// Por tiempo no hay volumen en kilos. En peso corporal solo cuenta el lastre: el peso
    /// del cuerpo no se registra por serie y sumarlo inflaría el volumen respecto a lo que
    /// el usuario ve en las series.
    public var volumeKg: Double {
        guard isWorkingSet, kind != .duration, weightKg > 0 else { return 0 }
        return weightKg * Double(reps)
    }

    /// 1RM estimado (Epley); solo en repeticiones y peso.
    public var estimatedOneRepMaxKg: Double? {
        guard kind == .weightReps, isWorkingSet else { return nil }
        return OneRepMax.epley(weightKg: weightKg, reps: reps)
    }

    /// Orden de "mejor serie": más peso y, a igual peso, más repeticiones (en los ejercicios
    /// por tiempo el peso es 0, así que gana la más larga; en peso corporal, más lastre o
    /// menos asistencia).
    public static func isLighter(_ lhs: SetSample, than rhs: SetSample) -> Bool {
        lhs.weightKg == rhs.weightKg ? lhs.reps < rhs.reps : lhs.weightKg < rhs.weightKg
    }
}

extension SetSample: Codable {
    private enum CodingKeys: String, CodingKey {
        case weightKg, reps, effort, side, kind
    }

    /// Los valores sugeridos guardados antes de existir `kind` no lo tienen: son de
    /// repeticiones y peso.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        weightKg = try container.decode(Double.self, forKey: .weightKg)
        reps = try container.decode(Int.self, forKey: .reps)
        effort = try container.decode(SetEffort.self, forKey: .effort)
        side = try container.decode(BodySide.self, forKey: .side)
        kind = try container.decodeIfPresent(ExerciseKind.self, forKey: .kind) ?? .weightReps
    }
}

/// Estimación de la repetición máxima (1RM).
public enum OneRepMax {
    /// Por encima de este número de repeticiones las fórmulas pierden fiabilidad
    /// y no se estima nada.
    public static let maximumReps = 12

    /// Fórmula de Epley: peso × (1 + reps / 30). Con 1 repetición devuelve el propio peso.
    /// `nil` si no hay peso o las repeticiones están fuera de `1...maximumReps`.
    public static func epley(weightKg: Double, reps: Int) -> Double? {
        guard weightKg.isFinite, weightKg > 0, (1...maximumReps).contains(reps) else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }
}

/// Resumen de un ejercicio en una sesión: lo que se compara entre entrenamientos.
public struct ExerciseSessionStats: Equatable, Sendable {
    /// Series efectivas (sin calentamientos ni series vacías).
    public let workingSets: Int
    /// Repeticiones de las series efectivas (sin las series por tiempo).
    public let totalReps: Int
    /// Segundos de las series efectivas por tiempo.
    public let totalSeconds: Int
    public let volumeKg: Double
    /// Serie efectiva más pesada; a igual peso, la de más repeticiones (por tiempo, la más
    /// larga). Solo tiene sentido dentro de un ejercicio.
    public let topSet: SetSample?
    /// Mejor 1RM estimado (Epley) entre las series efectivas de repeticiones y peso.
    public let estimatedOneRepMaxKg: Double?
    /// Tipo de las series si todas son del mismo; `nil` si no hay series o se mezclan
    /// (totales de un entrenamiento).
    public let kind: ExerciseKind?
    /// Más repeticiones en una serie efectiva de peso corporal sin asistencia (con o sin lastre).
    public let mostUnassistedReps: Int?

    public init(sets: [SetSample]) {
        let working = sets.filter(\.isWorkingSet)
        workingSets = working.count
        totalReps = working.filter { $0.kind != .duration }.reduce(0) { $0 + $1.reps }
        totalSeconds = working.compactMap(\.durationSeconds).reduce(0, +)
        volumeKg = working.reduce(0) { $0 + $1.volumeKg }
        topSet = working.max(by: SetSample.isLighter)
        estimatedOneRepMaxKg = working.compactMap(\.estimatedOneRepMaxKg).max()
        let kinds = Set(sets.map(\.kind))
        kind = kinds.count == 1 ? kinds.first : nil
        mostUnassistedReps = working.filter { $0.kind == .bodyweight && $0.weightKg >= 0 }.map(\.reps).max()
    }

    public var isEmpty: Bool { workingSets == 0 }
}

/// Comparación de una métrica entre una referencia (A) y otra medición (B).
public struct MetricComparison: Equatable, Sendable {
    public let baseline: Double?
    public let current: Double?

    public init(baseline: Double?, current: Double?) {
        self.baseline = baseline
        self.current = current
    }

    /// B − A; `nil` si falta alguno de los dos.
    public var difference: Double? {
        guard let baseline, let current else { return nil }
        return current - baseline
    }

    /// Cambio relativo (0,1 = +10 %); `nil` si falta un valor o la referencia es 0.
    public var relativeChange: Double? {
        guard let difference, let baseline, baseline != 0 else { return nil }
        return difference / abs(baseline)
    }
}

/// Récords de un ejercicio a partir de todas sus sesiones.
public struct ExerciseRecords: Equatable, Sendable {
    public let sessionCount: Int
    /// Mejor serie (`SetSample.isLighter`): la más pesada, la más larga por tiempo o la de
    /// más lastre / menos asistencia en peso corporal.
    public let heaviestSet: SetSample?
    public let bestEstimatedOneRepMaxKg: Double?
    public let bestSessionVolumeKg: Double?
    /// Serie por tiempo más larga, en segundos.
    public let longestSetSeconds: Int?
    /// Más repeticiones en una serie de peso corporal sin asistencia.
    public let mostBodyweightReps: Int?

    public init(sessions: [ExerciseSessionStats]) {
        let withWork = sessions.filter { !$0.isEmpty }
        sessionCount = withWork.count
        heaviestSet = withWork.compactMap(\.topSet).max(by: SetSample.isLighter)
        bestEstimatedOneRepMaxKg = withWork.compactMap(\.estimatedOneRepMaxKg).max()
        let bestVolume = withWork.map(\.volumeKg).max()
        bestSessionVolumeKg = bestVolume.flatMap { $0 > 0 ? $0 : nil }
        longestSetSeconds = withWork.compactMap { $0.topSet?.durationSeconds }.max()
        mostBodyweightReps = withWork.compactMap(\.mostUnassistedReps).max()
    }
}
