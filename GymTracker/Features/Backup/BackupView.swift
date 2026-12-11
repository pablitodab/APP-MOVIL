import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import GymCore
import GymData

/// Copia de seguridad: exportar todos los datos a un archivo (Archivos, OneDrive...) y
/// restaurarlos desde uno. Se abre desde Progreso.
struct BackupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var exportDocument: BackupDocument?
    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var isWorking = false
    @State private var lastExportAt = BackupService.lastExportAt
    @State private var pendingRestore: GymBackup?
    @State private var restoredSummary: GymBackup.Summary?
    @State private var safetyCopyName: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                exportSection
                shortcutSection
                restoreSection
            }
            .navigationTitle("Copia de seguridad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .disabled(isWorking)
            .overlay {
                if isWorking { ProgressView().controlSize(.large) }
            }
            .fileExporter(
                isPresented: $showsExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: exportDocument?.filename
            ) { result in
                exportDocument = nil
                if case .failure(let error) = result {
                    errorMessage = "No se pudo guardar la copia: \(error.localizedDescription)"
                }
            }
            .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url): Task { await read(url) }
                case .failure(let error): errorMessage = error.localizedDescription
                }
            }
            .confirmationDialog(
                "¿Sustituir todos los datos?",
                isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                titleVisibility: .visible,
                presenting: pendingRestore
            ) { backup in
                Button("Sustituir por la copia", role: .destructive) {
                    Task { await restore(backup) }
                }
            } message: { backup in
                Text(restoreMessage(for: backup))
            }
            .alert(
                "Copia restaurada",
                isPresented: Binding(get: { restoredSummary != nil }, set: { if !$0, restoredSummary != nil { finishRestore() } })
            ) {
                Button("OK") {}
            } message: {
                if let restoredSummary {
                    Text(restoredText(restoredSummary))
                }
            }
            .alert(
                "Copia de seguridad",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: Secciones

    private var exportSection: some View {
        Section {
            Button {
                Task { await export() }
            } label: {
                Label("Exportar copia…", systemImage: "square.and.arrow.up")
            }
            LabeledContent("Última copia") {
                if let lastExportAt {
                    Text(lastExportAt, format: .dateTime.day().month().year().hour().minute())
                } else {
                    Text("Nunca")
                }
            }
        } header: {
            Text("Exportar")
        } footer: {
            Text("Tus datos solo están en este iPhone. La copia es un archivo con todos ellos: entrenamientos, series, ejercicios, plantillas, plan, cardio, VO2max y lo recibido de Salud. Al exportar, elige una carpeta de OneDrive (o cualquier otra de Archivos). Si OneDrive no sale, actívalo en Archivos → Explorar → ··· → Editar.")
        }
    }

    private var shortcutSection: some View {
        Section {
            Label {
                Text("Acción «Exportar copia de GymTracker» + «Guardar archivo» en una carpeta de iCloud Drive, en una automatización diaria.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
        } header: {
            Text("Copia automática con Atajos")
        } footer: {
            Text("Cada ejecución crea un archivo con la fecha en el nombre, así se conservan copias de días anteriores. Atajos no deja elegir una carpeta fija de OneDrive: para OneDrive usa «Exportar copia…».")
        }
    }

    private var restoreSection: some View {
        Section {
            Button(role: .destructive) {
                showsImporter = true
            } label: {
                Label("Restaurar desde un archivo…", systemImage: "arrow.counterclockwise")
            }
        } header: {
            Text("Restaurar")
        } footer: {
            Text("Sustituye todos los datos de la app por los de la copia. Antes guarda lo que hay ahora en Archivos → En mi iPhone → GymTracker → Copias de seguridad, por si quieres volver atrás.")
        }
    }

    // MARK: Acciones

    private func export() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let file = try await BackupService.exportFile(context: context)
            exportDocument = BackupDocument(data: file.data, filename: file.filename)
            lastExportAt = BackupService.lastExportAt
            showsExporter = true
        } catch {
            errorMessage = "No se pudo crear la copia: \(error.localizedDescription)"
        }
    }

    private func read(_ url: URL) async {
        isWorking = true
        defer { isWorking = false }
        do {
            pendingRestore = try await BackupService.readBackup(at: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restore(_ backup: GymBackup) async {
        isWorking = true
        defer { isWorking = false }
        do {
            safetyCopyName = try await BackupService.restore(backup, context: context)
            restoredSummary = backup.summary
        } catch {
            errorMessage = "No se ha restaurado nada: \(error.localizedDescription)"
        }
    }

    /// Cierra la hoja y reconstruye la interfaz con los datos nuevos.
    private func finishRestore() {
        restoredSummary = nil
        dismiss()
        NotificationCenter.default.post(name: .gymDataDidRestore, object: nil)
    }

    // MARK: Textos

    private func restoreMessage(for backup: GymBackup) -> String {
        let exported = backup.exportedAt.formatted(date: .long, time: .shortened)
        return "Copia del \(exported): \(contents(backup.summary)). Lo que hay ahora en la app se sustituye (antes se guarda una copia en el iPhone)."
    }

    private func restoredText(_ summary: GymBackup.Summary) -> String {
        var text = "Restaurado: \(contents(summary))."
        if let safetyCopyName {
            text += " Los datos anteriores están en Copias de seguridad/\(safetyCopyName)."
        }
        return text
    }

    private func contents(_ summary: GymBackup.Summary) -> String {
        var parts = [
            "\(summary.finishedWorkouts) entrenamientos",
            "\(summary.sets) series",
            "\(summary.exercises) ejercicios",
            "\(summary.templates) plantillas",
            "\(summary.cardioSessions) sesiones de cardio",
        ]
        if summary.inProgressWorkouts > 0 { parts.append("1 entrenamiento en curso") }
        if summary.healthDays > 0 { parts.append("\(summary.healthDays) días de Salud") }
        return parts.joined(separator: ", ")
    }
}

/// Archivo JSON de la copia para `fileExporter`.
struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let data: Data
    let filename: String

    init(data: Data, filename: String) {
        self.data = data
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
        self.filename = configuration.file.filename ?? "GymTracker-copia.json"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
