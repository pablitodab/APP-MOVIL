#if DEBUG
import Foundation

/// Solo en Debug (nunca en el IPA): `scripts/smoke-ios.sh` abre la app en el simulador
/// con estos argumentos para sacar capturas con los datos de ejemplo de las previews,
/// sin tocar la base de datos real.
///
/// - `-screenshots`: usa `PreviewData` en memoria.
/// - `-tab progress|workouts|exercises|cardio`: pestaña inicial.
/// - `-openActiveWorkout`: abre el entrenamiento en curso.
/// - `-noActiveWorkout`: sin entrenamiento en curso (muestra la tarjeta de inicio).
/// - `-newExercise`: abre el formulario de ejercicio nuevo.
/// - `-newCardio`: abre el formulario para registrar una sesión de cardio.
/// - `-muscleSets`: Progreso desplazado hasta el mapa de músculos.
/// - `-statsRange week|month|year`: periodo inicial de Progreso.
/// - `-openMetric <StatsMetric.rawValue>`: abre la gráfica de esa métrica en Progreso.
/// - `-openPlan`: abre el editor del plan.
/// - `-openHistory`: abre el historial completo de entrenamientos.
/// - `-weeklyPlan`: plan por días de la semana en vez de ciclo.
/// - `-settings`: abre Ajustes.
/// - `-signingExpiresInHours N`: simula que la firma caduca dentro de N horas (aviso de Inicio).
///
/// Salud usa también datos de ejemplo en memoria, así no aparece la petición de permisos.
enum ScreenshotMode {
    private static let arguments = ProcessInfo.processInfo.arguments

    static var isEnabled: Bool { arguments.contains("-screenshots") }

    static var initialTab: String? {
        guard isEnabled, let index = arguments.firstIndex(of: "-tab"), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    static var opensActiveWorkout: Bool { isEnabled && arguments.contains("-openActiveWorkout") }

    static var opensNewExercise: Bool { isEnabled && arguments.contains("-newExercise") }

    static var opensCardioForm: Bool { isEnabled && arguments.contains("-newCardio") }

    static var scrollsToMuscleSets: Bool { isEnabled && arguments.contains("-muscleSets") }

    static var statsRange: String? { value(after: "-statsRange") }

    static var openMetric: String? { value(after: "-openMetric") }

    private static func value(after flag: String) -> String? {
        guard isEnabled, let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static var opensSettings: Bool { isEnabled && arguments.contains("-settings") }

    static var opensPlan: Bool { isEnabled && arguments.contains("-openPlan") }

    static var opensHistory: Bool { isEnabled && arguments.contains("-openHistory") }

    static var usesWeeklyPlan: Bool { isEnabled && arguments.contains("-weeklyPlan") }

    static var signingExpiresInHours: Double? {
        guard isEnabled, let index = arguments.firstIndex(of: "-signingExpiresInHours"), arguments.indices.contains(index + 1) else {
            return nil
        }
        return Double(arguments[index + 1])
    }

    static var includesWorkoutInProgress: Bool { !arguments.contains("-noActiveWorkout") }
}
#endif
