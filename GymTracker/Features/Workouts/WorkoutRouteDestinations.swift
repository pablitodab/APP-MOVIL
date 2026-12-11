import SwiftUI
import SwiftData
import GymCore
import GymData

/// Destinos de navegación de entrenamientos, compartidos por las pestañas que los usan.
enum WorkoutRoute: Hashable {
    case workout(Workout)
    case exercise(ExerciseDefinition)
    case comparison(baseline: Workout?, current: Workout)
    case templates
    case template(WorkoutTemplate)
    case plan
    /// Historial completo de entrenamientos.
    case history
}

extension View {
    /// Resuelve los `WorkoutRoute` de un `NavigationStack(path:)`: detalle de entreno,
    /// historial de ejercicio, comparación, plantillas y plan. «Repetir» y empezar desde una
    /// plantilla usan el `WorkoutLauncher` del entorno y vacían `path`.
    func workoutRouteDestinations(path: Binding<NavigationPath>) -> some View {
        navigationDestination(for: WorkoutRoute.self) { route in
            WorkoutRouteDestination(route: route, path: path)
        }
    }
}

private struct WorkoutRouteDestination: View {
    let route: WorkoutRoute
    @Binding var path: NavigationPath

    @Environment(\.modelContext) private var context
    @Environment(WorkoutLauncher.self) private var launcher
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil })
    private var inProgress: [Workout]

    var body: some View {
        switch route {
        case .workout(let workout):
            WorkoutDetailView(
                workout: workout,
                canRepeat: inProgress.isEmpty,
                onRepeat: { start { launcher.start(template: workout, in: context) } },
                onSaveAsTemplate: { saveAsTemplate(workout) }
            )
        case .exercise(let definition):
            ExerciseHistoryView(definition: definition, linksToWorkouts: true)
        case .comparison(let baseline, let current):
            WorkoutComparisonView(baseline: baseline, current: current)
        case .templates:
            TemplateListView(
                canStart: inProgress.isEmpty,
                onStart: { template in start { launcher.start(from: template, in: context) } },
                onCreate: { name in path.append(WorkoutRoute.template(WorkoutTemplate.create(named: name, in: context))) }
            )
        case .template(let template):
            TemplateEditorView(
                template: template,
                canStart: inProgress.isEmpty,
                onStart: { template in start { launcher.start(from: template, in: context) } }
            )
        case .plan:
            PlanEditorView()
        case .history:
            WorkoutHistoryScreen()
        }
    }

    /// Al empezar, la pila vuelve a la raíz para que al cerrar el entreno no quede una
    /// pantalla de detalle encima.
    private func start(_ begin: () -> Bool) {
        if begin() { path = NavigationPath() }
    }

    /// Plantilla con los ejercicios y series de un entrenamiento terminado; abre su editor
    /// para cambiarle el nombre o ajustarla.
    private func saveAsTemplate(_ workout: Workout) {
        let template = WorkoutTemplate.make(from: workout, in: context)
        context.saveNow()
        path.append(WorkoutRoute.template(template))
    }
}

extension WorkoutTemplate {
    /// Crea y guarda una plantilla vacía con el nombre limpio.
    static func create(named name: String, in context: ModelContext) -> WorkoutTemplate {
        let template = WorkoutTemplate(name: ExerciseName.clean(name))
        context.insert(template)
        context.saveNow()
        return template
    }
}
