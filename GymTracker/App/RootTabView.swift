import SwiftUI

/// Navegación principal: Progreso, Entrenamiento (fuerza), Ejercicios y Cardio.
///
/// El entrenamiento en curso se presenta aquí, a pantalla completa por encima de las
/// pestañas, para que cualquiera de ellas pueda empezarlo (`WorkoutLauncher`).
struct RootTabView: View {
    enum Tab: Hashable {
        case progress
        case workouts
        case exercises
        case cardio
    }

    @State private var selection: Tab
    @State private var launcher = WorkoutLauncher()
    /// Cambia al restaurar una copia: se reconstruyen las pestañas para que ninguna pantalla
    /// siga mostrando modelos borrados.
    @State private var dataGeneration = 0

    init() {
        Theme.configureAppearance()
        var initial = Tab.workouts
        #if DEBUG
        if ScreenshotMode.initialTab == "progress" { initial = .progress }
        if ScreenshotMode.initialTab == "exercises" { initial = .exercises }
        if ScreenshotMode.initialTab == "cardio" { initial = .cardio }
        #endif
        _selection = State(initialValue: initial)
    }

    var body: some View {
        content
            .id(dataGeneration)
            .fontDesign(.rounded)
            .onReceive(NotificationCenter.default.publisher(for: .gymDataDidRestore)) { _ in
                dataGeneration += 1
            }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        if ScreenshotMode.isEnabled {
            tabs
                .modelContainer(PreviewData.screenshotContainer)
                .environment(\.healthService, StatsPreviewData.healthService)
        } else {
            tabs
        }
        #else
        tabs
        #endif
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            StatsScreen()
                .tabItem { Label("Progreso", systemImage: "chart.bar.fill") }
                .tag(Tab.progress)

            WorkoutsScreen()
                .tabItem { Label("Entrenamiento", systemImage: "figure.strengthtraining.traditional") }
                .tag(Tab.workouts)

            ExercisesScreen()
                .tabItem { Label("Ejercicios", systemImage: "dumbbell.fill") }
                .tag(Tab.exercises)

            CardioScreen()
                .tabItem { Label("Cardio", systemImage: "figure.run") }
                .tag(Tab.cardio)
        }
        .fullScreenCover(item: $launcher.presented) { workout in
            ActiveWorkoutView(workout: workout)
        }
        .alert(
            "No se pudo empezar",
            isPresented: Binding(get: { launcher.errorMessage != nil }, set: { if !$0 { launcher.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(launcher.errorMessage ?? "")
        }
        .environment(launcher)
    }
}

#Preview {
    RootTabView()
        .modelContainer(PreviewData.container)
}
