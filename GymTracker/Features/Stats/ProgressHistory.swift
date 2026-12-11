import SwiftUI
import SwiftData
import GymCore
import GymData

/// Destinos propios de la pestaña Progreso. Los de entrenamientos van por `WorkoutRoute`.
enum ProgressRoute: Hashable {
    case metric(StatsMetric)
    case history
}

/// Entrenamientos del periodo elegido, del más reciente al más antiguo, con acceso al
/// historial completo.
struct PeriodWorkoutsCard: View {
    /// Del periodo, ya ordenados del más reciente al más antiguo.
    let workouts: [Workout]
    /// Entrenamientos terminados en total, de cualquier periodo.
    let totalCount: Int

    private static let visibleLimit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Label("Entrenamientos", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Spacer()
                if totalCount > 0 {
                    NavigationLink(value: ProgressRoute.history) {
                        Text("Ver todo")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }

            if workouts.isEmpty {
                Text(totalCount == 0 ? "Cuando termines tu primer entrenamiento aparecerá aquí." : "Sin entrenos en este periodo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(workouts.prefix(Self.visibleLimit).enumerated()), id: \.element.id) { index, workout in
                        if index > 0 { Divider() }
                        NavigationLink(value: WorkoutRoute.workout(workout)) {
                            HStack {
                                WorkoutHistoryRow(workout: workout)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, Theme.Spacing.xs)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if workouts.count > Self.visibleLimit {
                    NavigationLink(value: ProgressRoute.history) {
                        Text("Ver los \(workouts.count) del periodo en el historial")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .gymCard()
    }
}

/// Historial completo: búsqueda, comparar entrenamientos, detalle y borrar.
struct WorkoutHistoryScreen: View {
    @Environment(\.modelContext) private var context
    @State private var searchText = ""
    @State private var pendingDeletion: Workout?

    var body: some View {
        GymList {
            WorkoutHistorySections(searchText: searchText) { pendingDeletion = $0 }
        }
        .searchable(text: $searchText, prompt: Text("Buscar por nombre o ejercicio"))
        .navigationTitle("Historial")
        .confirmationDialog(
            "¿Eliminar este entrenamiento?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { workout in
            Button("Eliminar", role: .destructive) {
                context.delete(workout)
                context.saveNow()
            }
        } message: { _ in
            Text("Se borra del historial de la app. Si se registró en Salud, ese registro sigue allí y se borra desde la app Salud.")
        }
    }
}
