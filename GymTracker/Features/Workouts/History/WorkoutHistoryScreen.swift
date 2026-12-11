import SwiftUI
import SwiftData
import GymCore
import GymData

/// Últimos entrenamientos terminados en la pestaña Entrenamiento, con «Ver todos».
struct RecentWorkoutsSection: View {
    /// Terminados, del más reciente al más antiguo.
    let workouts: [Workout]
    let onShowAll: () -> Void

    static let limit = 6

    var body: some View {
        Section {
            if workouts.isEmpty {
                Text("Cuando termines tu primer entrenamiento aparecerá aquí.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(workouts.prefix(Self.limit)) { workout in
                    NavigationLink(value: WorkoutRoute.workout(workout)) {
                        WorkoutHistoryRow(workout: workout)
                    }
                }
            }
        } header: {
            HStack {
                Text("Últimos entrenamientos")
                Spacer()
                if !workouts.isEmpty {
                    Button("Ver todos", action: onShowAll)
                        .font(.subheadline.weight(.semibold))
                        .textCase(nil)
                }
            }
        }
    }
}

/// Historial completo: comparar, búsqueda por nombre o fecha, detalle y borrar.
struct WorkoutHistoryScreen: View {
    @Environment(\.modelContext) private var context
    @State private var searchText = ""
    @State private var pendingDeletion: Workout?

    var body: some View {
        GymList {
            WorkoutHistorySections(searchText: searchText) { pendingDeletion = $0 }
        }
        .searchable(text: $searchText, prompt: Text("Buscar por nombre o fecha"))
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
