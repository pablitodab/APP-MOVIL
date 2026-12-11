import SwiftUI
import SwiftData
import GymData

/// Empieza entrenamientos y presenta el que está en curso a pantalla completa desde
/// cualquier pestaña. Vive en `RootTabView`, que pone la pantalla completa y la alerta de
/// error; las pantallas lo leen del entorno.
@MainActor
@Observable
final class WorkoutLauncher {
    /// Entrenamiento abierto a pantalla completa.
    var presented: Workout?
    /// Error al empezar, para la alerta.
    var errorMessage: String?

    /// Empieza un entrenamiento vacío o repitiendo uno terminado. Devuelve si se empezó.
    @discardableResult
    func start(template: Workout?, in context: ModelContext) -> Bool {
        begin(in: context) { try Workout.start(in: context, template: template) }
    }

    /// Empieza un entrenamiento desde una plantilla. Devuelve si se empezó.
    @discardableResult
    func start(from template: WorkoutTemplate, in context: ModelContext) -> Bool {
        begin(in: context) { try Workout.start(in: context, from: template) }
    }

    private func begin(in context: ModelContext, _ make: () throws -> Workout) -> Bool {
        do {
            let workout = try make()
            try context.save()
            presented = workout
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
