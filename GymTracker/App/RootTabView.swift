import SwiftUI

/// Navegación principal: Progreso, Entrenamientos (fuerza) y Cardio.
struct RootTabView: View {
    enum Tab: Hashable {
        case progress
        case workouts
        case cardio
    }

    @State private var selection: Tab
    /// Cambia al restaurar una copia: se reconstruyen las pestañas para que ninguna pantalla
    /// siga mostrando modelos borrados.
    @State private var dataGeneration = 0

    init() {
        Theme.configureAppearance()
        var initial = Tab.workouts
        #if DEBUG
        if ScreenshotMode.initialTab == "progress" { initial = .progress }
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
                .tabItem { Label("Progreso", systemImage: "chart.bar.xaxis") }
                .tag(Tab.progress)

            WorkoutsScreen()
                .tabItem { Label("Entrenamientos", systemImage: "dumbbell.fill") }
                .tag(Tab.workouts)

            CardioScreen()
                .tabItem { Label("Cardio", systemImage: "figure.run") }
                .tag(Tab.cardio)
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(PreviewData.container)
}
