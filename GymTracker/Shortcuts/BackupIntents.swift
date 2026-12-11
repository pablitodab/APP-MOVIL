import AppIntents
import Foundation
import UniformTypeIdentifiers
import GymData

/// Copia de seguridad para Atajos: devuelve el archivo JSON con todos los datos. Detrás va
/// «Guardar archivo» en una carpeta de iCloud Drive, y con una
/// automatización diaria queda una copia cada día sin abrir la app.
struct ExportBackupIntent: AppIntent {
    static let title: LocalizedStringResource = "Exportar copia de GymTracker"
    static let description = IntentDescription(
        "Devuelve un archivo con todos los datos de GymTracker (entrenamientos, ejercicios, plantillas, plan, cardio y datos de Salud). Ponle detrás «Guardar archivo» con «Preguntar dónde guardar» desactivado y una carpeta de iCloud Drive (Atajos no deja elegir una carpeta fija de OneDrive). Se restaura en GymTracker → Progreso → Copia de seguridad.",
        categoryName: "Copia de seguridad"
    )

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard case .success(let container) = AppDependencies.shared.persistence else {
            throw BackupIntentError.databaseUnavailable
        }
        let file = try await BackupService.exportFile(context: container.mainContext)
        return .result(value: IntentFile(data: file.data, filename: file.filename, type: .json))
    }
}

enum BackupIntentError: Error, LocalizedError {
    case databaseUnavailable

    var errorDescription: String? {
        switch self {
        case .databaseUnavailable:
            return "GymTracker no puede abrir su base de datos, así que no hay copia. Abre la app para ver el error."
        }
    }
}
