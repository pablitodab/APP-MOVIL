import Foundation
import SwiftData
import UniformTypeIdentifiers
import GymCore
import GymData

/// Exportar y restaurar la copia de seguridad (`GymBackup`) desde la interfaz y desde Atajos.
///
/// Sin iCloud ni App Groups (firma gratuita), la copia sale como archivo JSON: el usuario la
/// guarda en Archivos/OneDrive con el selector del sistema o con el atajo diario.
@MainActor
enum BackupService {
    nonisolated private static let lastExportKey = "backup.lastExportAt"
    /// Copias automáticas antes de restaurar que se conservan.
    private static let keptSafetyCopies = 5

    /// Última vez que se generó una copia (desde la app o desde Atajos).
    nonisolated static var lastExportAt: Date? {
        UserDefaults.standard.object(forKey: lastExportKey) as? Date
    }

    /// Copia completa: almacén de SwiftData y datos recibidos de Salud con el atajo.
    static func makeBackup(context: ModelContext, now: Date = .now) async throws -> GymBackup {
        let bridge = await AppDependencies.shared.bridgeStore.snapshot()
        return try GymBackup.make(from: context, healthBridge: bridge, appVersion: appVersion, now: now)
    }

    /// JSON y nombre de archivo de una copia nueva. Anota la fecha como última copia.
    static func exportFile(context: ModelContext, now: Date = .now) async throws -> (data: Data, filename: String) {
        let data = try await makeBackup(context: context, now: now).encoded()
        UserDefaults.standard.set(now, forKey: lastExportKey)
        return (data, fileName(for: now))
    }

    /// "GymTracker-copia-2026-12-11-1930.json" (hora local): ordenadas por nombre = por fecha.
    nonisolated static func fileName(for date: Date, prefix: String = "GymTracker-copia") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return "\(prefix)-\(formatter.string(from: date)).json"
    }

    /// Lee una copia elegida en Archivos (OneDrive incluido) y la valida.
    nonisolated static func readBackup(at url: URL) async throws -> GymBackup {
        try await Task.detached(priority: .userInitiated) {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            // Lectura coordinada: los proveedores como OneDrive descargan el archivo si
            // solo estaba en la nube.
            var coordinationError: NSError?
            var result: Result<Data, any Error> = .failure(CocoaError(.fileReadUnknown))
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
                result = Result { try Data(contentsOf: readURL) }
            }
            if let coordinationError { throw coordinationError }
            return try GymBackup.decode(result.get())
        }.value
    }

    /// Sustituye todos los datos por los de la copia.
    ///
    /// Antes guarda una copia de lo que hay ahora en *Archivos → En mi iPhone → GymTracker →
    /// Copias de seguridad* para poder deshacerlo; si no puede guardarla, no restaura nada.
    /// - Returns: nombre de la copia de seguridad previa.
    @discardableResult
    static func restore(_ backup: GymBackup, context: ModelContext, now: Date = .now) async throws -> String {
        let safetyName = try await saveSafetyCopy(context: context, now: now)
        try backup.restore(into: context)
        if let bridge = backup.healthBridge {
            try await AppDependencies.shared.bridgeStore.replaceState(bridge)
            NotificationCenter.default.post(name: .healthBridgeDidChange, object: nil)
        }
        return safetyName
    }

    static var safetyCopiesFolder: URL {
        URL.documentsDirectory.appendingPathComponent("Copias de seguridad", isDirectory: true)
    }

    private static func saveSafetyCopy(context: ModelContext, now: Date) async throws -> String {
        let data = try await makeBackup(context: context, now: now).encoded()
        let folder = safetyCopiesFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = fileName(for: now, prefix: "antes-de-restaurar")
        try data.write(to: folder.appendingPathComponent(name), options: .atomic)
        pruneSafetyCopies(in: folder)
        return name
    }

    private static func pruneSafetyCopies(in folder: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        let old = names.filter { $0.hasPrefix("antes-de-restaurar-") }.sorted().dropLast(keptSafetyCopies)
        for name in old {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

extension Notification.Name {
    /// Se han sustituido todos los datos: la interfaz se reconstruye para no mostrar
    /// modelos borrados.
    static let gymDataDidRestore = Notification.Name("GymTracker.gymDataDidRestore")
}
