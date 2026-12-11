import Foundation
import GymCore

/// Formatos de texto compartidos por la pestaña Entrenamientos (locale del sistema: "82,5 kg").
enum WorkoutFormat {
    static func weight(_ kg: Double) -> String {
        "\(kg.formatted(.number.precision(.fractionLength(0...2)))) kg"
    }

    static func volume(_ kg: Double) -> String {
        "\(kg.formatted(.number.precision(.fractionLength(0)))) kg"
    }

    static func kcal(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)))) kcal"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(seconds, 0))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// Segundos de una serie por tiempo: "45 s", "1:30 min".
    static func seconds(_ seconds: Int) -> String {
        let value = max(0, seconds)
        guard value >= 60 else { return "\(value) s" }
        return "\(value / 60):\(String(format: "%02d", value % 60)) min"
    }

    /// Kilos con signo para el lastre (+) o la asistencia (−) de peso corporal: "+10 kg".
    static func load(_ kg: Double) -> String {
        let sign = kg > 0 ? "+" : (kg < 0 ? "−" : "")
        return sign + weight(abs(kg))
    }

    /// "80 × 8", "80 × 8 I", "12 reps" (sin peso), "45 s" (por tiempo),
    /// "+10 kg × 8" (lastre) u "8 reps (asist. 20 kg)" (asistencia).
    static func set(_ sample: SetSample) -> String {
        let number = sample.weightKg.formatted(.number.precision(.fractionLength(0...2)))
        var text: String
        switch sample.kind {
        case .duration:
            text = seconds(sample.reps)
        case .bodyweight where sample.weightKg > 0:
            text = "+\(number) kg × \(sample.reps)"
        case .bodyweight where sample.weightKg < 0:
            text = "\(sample.reps) reps (asist. \(weight(-sample.weightKg)))"
        case .weightReps where sample.weightKg > 0:
            text = "\(number) × \(sample.reps)"
        case .weightReps, .bodyweight:
            text = "\(sample.reps) reps"
        }
        if !sample.side.shortLabel.isEmpty {
            text += " \(sample.side.shortLabel)"
        }
        return text
    }

    /// Resumen corto de una lista de series: "40 × 12 · 80 × 8 · 80 × 6".
    static func sets(_ samples: [SetSample], limit: Int = 6) -> String {
        let shown = samples.prefix(limit).map(set)
        let extra = samples.count > limit ? " · +\(samples.count - limit)" : ""
        return shown.joined(separator: " · ") + extra
    }

    /// Valor de un récord en su unidad: "105 kg", "1:30 min", "12 reps", "+10 kg".
    static func recordValue(_ value: Double, metric: PersonalRecord.Metric) -> String {
        switch metric {
        case .estimatedOneRepMax, .heaviestWeight: return weight(value)
        case .longestDuration: return seconds(Int(value))
        case .mostReps: return "\(Int(value)) reps"
        case .heaviestLoad: return value == 0 ? "sin asistencia" : load(value)
        }
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    static func dayAndTime(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

/// Qué representa un valor numérico, para formatear y colorear diferencias.
enum MetricKind {
    case weight
    case volume
    case kcal
    case duration
    case count
    // Cardio (ver `CardioFormat`).
    case preciseDuration
    case distance
    case pace
    case speed
    case heartRate
    case percent
    case vo2Max

    func format(_ value: Double) -> String {
        switch self {
        case .preciseDuration: return CardioFormat.duration(value)
        case .distance: return CardioFormat.distance(value)
        case .pace: return CardioFormat.pace(value)
        case .speed: return CardioFormat.speed(value)
        case .heartRate: return CardioFormat.heartRate(value)
        case .percent: return CardioFormat.percent(value)
        case .vo2Max: return CardioFormat.vo2Max(value)
        case .weight: return WorkoutFormat.weight(value)
        case .volume: return WorkoutFormat.volume(value)
        case .kcal: return WorkoutFormat.kcal(value)
        case .duration: return WorkoutFormat.duration(value)
        case .count: return value.formatted(.number.precision(.fractionLength(0)))
        }
    }

    /// Diferencia con signo: "+5 kg", "−12 min".
    func formatDifference(_ value: Double) -> String {
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "±")
        return sign + format(abs(value))
    }
}
