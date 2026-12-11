import SwiftUI
import GymCore
import GymData

extension PersonalRecord.Metric {
    /// Nombre del récord en la interfaz.
    var title: String {
        switch self {
        case .estimatedOneRepMax: return "1RM estimado"
        case .heaviestWeight: return "Peso máximo"
        case .longestDuration: return "Tiempo máximo"
        case .mostReps: return "Más repeticiones"
        case .heaviestLoad: return "Carga máxima"
        }
    }
}

extension PersonalRecord {
    /// "Peso máximo: 105 kg (antes 100 kg)". En repeticiones de peso corporal añade la carga
    /// con la que se hicieron, porque solo se comparan con esa carga o una más difícil.
    var summary: String {
        var text = "\(metric.title): \(WorkoutFormat.recordValue(displayed(value), metric: metric))"
        if metric == .mostReps, set.weightKg > 0 {
            text += " con \(WorkoutFormat.load(set.weightKg))"
        } else if metric == .mostReps, set.weightKg < 0 {
            text += " con asist. \(WorkoutFormat.weight(-set.weightKg))"
        }
        return text + " (antes \(WorkoutFormat.recordValue(displayed(previous), metric: metric)))"
    }

    /// El 1RM estimado sale con muchos decimales: se muestra con uno.
    private func displayed(_ number: Double) -> Double {
        metric == .estimatedOneRepMax ? (number * 10).rounded() / 10 : number
    }
}

/// Etiqueta del tipo de ejercicio cuando no es el de por defecto: "Por tiempo".
struct ExerciseKindTag: View {
    let kind: ExerciseKind

    var body: some View {
        Label(kind.displayName, systemImage: kind.systemImage)
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.fieldBackground))
            .accessibilityLabel("Tipo: \(kind.displayName)")
    }
}

/// Aviso que aparece unos segundos al batir un récord marcando una serie.
struct RecordToast: View {
    let exerciseName: String
    let records: [PersonalRecord]

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: "trophy.fill")
                .font(.title2)
                .foregroundStyle(.yellow)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("¡Nuevo récord! · \(exerciseName)")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(2)
                ForEach(records, id: \.metric) { record in
                    Text(record.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.m)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.yellow.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
    }
}

/// Lista de récords de un entrenamiento (resumen al terminar y detalle).
struct WorkoutRecordsSection: View {
    let records: [ExerciseRecordsInWorkout]

    var body: some View {
        if !records.isEmpty {
            Section {
                ForEach(records) { item in
                    HStack(alignment: .top, spacing: Theme.Spacing.m) {
                        Image(systemName: "trophy.fill")
                            .foregroundStyle(.yellow)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.exercise.name)
                                .font(.subheadline.weight(.semibold))
                            ForEach(item.records, id: \.metric) { record in
                                Text(record.summary)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text(records.count == 1 ? "Récord personal" : "Récords personales")
            }
        }
    }
}
