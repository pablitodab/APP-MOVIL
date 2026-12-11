import SwiftUI
import GymCore

/// Destinos propios de la pestaña Progreso.
enum ProgressRoute: Hashable {
    case metric(StatsMetric)
}

/// Métricas de la pestaña Progreso.
enum StatsMetric: String, CaseIterable, Identifiable {
    case workouts
    case trainingTime
    case activeEnergy
    case exerciseMinutes
    case steps
    case distance
    case basalEnergy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workouts: return "Entrenamientos"
        case .trainingTime: return "Tiempo de entreno"
        case .steps: return "Pasos"
        case .distance: return "Distancia"
        case .exerciseMinutes: return "Minutos de ejercicio"
        case .activeEnergy: return "Kcal activas"
        case .basalEnergy: return "Kcal basales"
        }
    }

    var systemImage: String {
        switch self {
        case .workouts: return "dumbbell.fill"
        case .trainingTime: return "stopwatch.fill"
        case .steps: return "figure.walk"
        case .distance: return "map"
        case .exerciseMinutes: return "figure.run"
        case .activeEnergy: return "flame.fill"
        case .basalEnergy: return "bed.double.fill"
        }
    }

    var color: Color {
        switch self {
        case .workouts: return .accentColor
        case .trainingTime: return .blue
        case .steps: return .green
        case .distance: return .teal
        case .exerciseMinutes: return .mint
        case .activeEnergy: return .orange
        case .basalEnergy: return .purple
        }
    }

    /// `nil` para las métricas que salen de la app (entrenos y tiempo), no de Salud.
    var healthMetric: HealthMetric? {
        switch self {
        case .steps: return .steps
        case .distance: return .distance
        case .exerciseMinutes: return .exerciseMinutes
        case .activeEnergy: return .activeEnergy
        case .basalEnergy: return .basalEnergy
        case .workouts, .trainingTime: return nil
        }
    }

    /// Subir o bajar no es ni bueno ni malo (las kcal basales dependen del peso, no del esfuerzo).
    var isNeutral: Bool { self == .basalEnergy }

    /// Valor en la unidad del gráfico: km para distancia, minutos para tiempo.
    func chartValue(fromRaw raw: Double) -> Double {
        switch self {
        case .distance: return raw / 1000
        default: return raw
        }
    }

    func format(raw: Double, calendar: Calendar) -> String {
        switch self {
        case .workouts:
            return StatsFormat.number(raw, calendar: calendar)
        case .steps:
            return StatsFormat.number(raw, calendar: calendar)
        case .distance:
            return StatsFormat.number(raw / 1000, fractionDigits: 1, calendar: calendar) + " km"
        case .trainingTime, .exerciseMinutes:
            return StatsFormat.duration(minutes: raw)
        case .activeEnergy, .basalEnergy:
            return StatsFormat.number(raw, calendar: calendar) + " kcal"
        }
    }
}

/// Valores de todas las métricas en un periodo, con el periodo anterior para comparar.
///
/// Unidades base: entrenos, minutos, pasos, metros y kcal. Los datos de la app (entrenos y
/// tiempo) valen aunque sean 0; los de Salud con total 0 se tratan como «sin datos», porque
/// Salud devuelve ceros tanto si no hay datos como si no hay permiso.
@MainActor
struct PeriodMetricValues {
    let period: StatsPeriod
    let training: TrainingPeriodStats
    /// Tramo comparable del periodo anterior; `nil` si no hay con qué comparar.
    let previousTraining: TrainingTotals?
    let health: HealthStatsLoader
    let calendar: Calendar

    private var loadedHealth: HealthPeriodStats? {
        if case .loaded(let stats) = health.state, stats.period == period { return stats }
        return nil
    }

    func isLoading(_ metric: StatsMetric) -> Bool {
        guard metric.healthMetric != nil else { return false }
        switch health.state {
        case .idle, .loading: return true
        case .loaded(let stats): return stats.period != period
        case .unavailable, .failed: return false
        }
    }

    /// Total del periodo; `nil` = sin datos.
    func total(of metric: StatsMetric) -> Double? {
        switch metric {
        case .workouts: return Double(training.workoutCount)
        case .trainingTime: return training.totalSeconds / 60
        default:
            guard let healthMetric = metric.healthMetric, let stats = loadedHealth else { return nil }
            let value = stats.totals.value(of: healthMetric)
            return value > 0 ? value : nil
        }
    }

    /// Diferencia con el tramo comparable del periodo anterior; `nil` si no hay datos en alguno.
    func change(of metric: StatsMetric) -> PeriodChange? {
        guard let current = total(of: metric) else { return nil }
        let previous: Double
        switch metric {
        case .workouts:
            guard let previousTraining else { return nil }
            previous = Double(previousTraining.workoutCount)
        case .trainingTime:
            guard let previousTraining else { return nil }
            previous = previousTraining.totalSeconds / 60
        default:
            guard let healthMetric = metric.healthMetric, let totals = health.previousTotals else { return nil }
            previous = totals.value(of: healthMetric)
            // Sin datos de Salud en el periodo anterior no hay comparación honesta.
            guard previous > 0 else { return nil }
        }
        if current == 0, previous == 0 { return nil }
        return PeriodChange(current: current, previous: previous)
    }

    /// Valores por barra en la unidad del gráfico; `nil` mientras no hay datos que mostrar.
    func bucketValues(of metric: StatsMetric) -> [Double]? {
        switch metric {
        case .workouts: return training.buckets.map { Double($0.workoutCount) }
        case .trainingTime: return training.buckets.map { $0.seconds / 60 }
        default:
            guard let healthMetric = metric.healthMetric, let stats = loadedHealth else { return nil }
            return stats.buckets.map { metric.chartValue(fromRaw: $0.totals.value(of: healthMetric)) }
        }
    }

    /// Valor de una barra en unidades base.
    func rawBucketValue(of metric: StatsMetric, at index: Int) -> Double? {
        switch metric {
        case .workouts:
            guard training.buckets.indices.contains(index) else { return nil }
            return Double(training.buckets[index].workoutCount)
        case .trainingTime:
            guard training.buckets.indices.contains(index) else { return nil }
            return training.buckets[index].seconds / 60
        default:
            guard let healthMetric = metric.healthMetric, let stats = loadedHealth, stats.buckets.indices.contains(index) else { return nil }
            return stats.buckets[index].totals.value(of: healthMetric)
        }
    }

    /// Línea de apoyo: media por entreno o por día.
    func detail(of metric: StatsMetric) -> String? {
        switch metric {
        case .workouts:
            guard training.trainingDayCount > 0 else { return nil }
            return training.trainingDayCount == 1 ? "1 día entrenado" : "\(training.trainingDayCount) días entrenados"
        case .trainingTime:
            guard training.workoutCount > 0 else { return nil }
            let average = StatsFormat.duration(minutes: training.totalSeconds / 60 / Double(training.workoutCount))
            return "\(average) por entreno"
        default:
            guard
                let healthMetric = metric.healthMetric,
                total(of: metric) != nil,
                let average = loadedHealth?.dailyAverage?.value(of: healthMetric)
            else { return nil }
            return "\(metric.format(raw: average, calendar: calendar))/día"
        }
    }

    /// "+12 %", "−1", "+45 min" o "Igual".
    func changeText(of metric: StatsMetric, _ change: PeriodChange) -> String {
        if change.direction == .same { return "Igual" }
        let sign = change.difference > 0 ? "+" : "−"
        if metric == .workouts {
            return sign + StatsFormat.number(abs(change.difference), calendar: calendar)
        }
        if let relative = change.relative {
            let percent = abs(relative * 100)
            return sign + StatsFormat.number(percent, fractionDigits: percent < 10 ? 1 : 0, calendar: calendar) + " %"
        }
        return sign + metric.format(raw: abs(change.difference), calendar: calendar)
    }
}
