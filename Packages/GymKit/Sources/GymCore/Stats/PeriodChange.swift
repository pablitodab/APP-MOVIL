import Foundation

/// Diferencia de una métrica frente al periodo anterior.
public struct PeriodChange: Equatable, Sendable {
    public let current: Double
    public let previous: Double

    public init(current: Double, previous: Double) {
        self.current = current
        self.previous = previous
    }

    public var difference: Double { current - previous }

    /// Cambio relativo (0,12 = +12 %). `nil` si el anterior era 0: no hay base para un porcentaje.
    public var relative: Double? {
        previous > 0 ? difference / previous : nil
    }

    public enum Direction: Equatable, Sendable {
        case up
        case down
        case same
    }

    public var direction: Direction {
        if abs(difference) < 1e-9 { return .same }
        return difference > 0 ? .up : .down
    }
}

extension HealthTotals {
    /// Suma de los resúmenes diarios que caen en `interval` (fin excluido).
    public static func sum(_ summaries: [HealthDaySummary], in interval: DateInterval) -> HealthTotals {
        var totals = HealthTotals.zero
        for summary in summaries where summary.day >= interval.start && summary.day < interval.end {
            totals.add(summary)
        }
        return totals
    }
}

/// Entrenos y tiempo de entrenamiento en un tramo, para comparar con el periodo actual.
public struct TrainingTotals: Equatable, Sendable {
    public let workoutCount: Int
    public let totalSeconds: TimeInterval

    /// Cuenta los entrenamientos que empiezan dentro de `interval` (fin excluido),
    /// igual que `TrainingPeriodStats`.
    public init(workouts: [WorkoutSpan], in interval: DateInterval) {
        let inside = workouts.filter { $0.start >= interval.start && $0.start < interval.end }
        self.workoutCount = inside.count
        self.totalSeconds = inside.reduce(0) { $0 + $1.duration }
    }
}
