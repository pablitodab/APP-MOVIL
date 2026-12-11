import SwiftUI
import SwiftData
import GymData

/// Pestaña "Ejercicios": catálogo con filtro por músculo y, en cada ejercicio, su
/// historial y progresión.
struct ExercisesScreen: View {
    @State private var path = NavigationPath()
    @State private var searchText = ""
    @State private var creatingExercise = false

    var body: some View {
        NavigationStack(path: $path) {
            GymList {
                ExerciseHistorySections(searchText: searchText) { creatingExercise = true }
            }
            .searchable(text: $searchText, prompt: Text("Buscar ejercicio"))
            .navigationTitle("Ejercicios")
            .settingsButton()
            .workoutRouteDestinations(path: $path)
            .sheet(isPresented: $creatingExercise) {
                ExerciseFormSheet(mode: .create(initialName: searchText))
            }
            #if DEBUG
            .task {
                if ScreenshotMode.opensNewExercise { creatingExercise = true }
            }
            #endif
        }
    }
}

#Preview {
    ExercisesScreen()
        .modelContainer(PreviewData.container)
        .environment(WorkoutLauncher())
}
