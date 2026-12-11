import SwiftUI
import UIKit
import UserNotifications
import GymCore

extension View {
    /// Engranaje arriba a la derecha que abre los ajustes. Va dentro del `NavigationStack`
    /// de cada pestaña.
    func settingsButton() -> some View {
        modifier(SettingsButton())
    }
}

private struct SettingsButton: ViewModifier {
    @State private var showsSettings = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsSettings = true
                    } label: {
                        Label("Ajustes", systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showsSettings) {
                SettingsView()
            }
            #if DEBUG
            .task {
                if ScreenshotMode.opensSettings { showsSettings = true }
            }
            #endif
    }
}

/// Ajustes en un solo sitio: preferencias del entreno, copia de seguridad, Salud y Atajos,
/// caducidad de la firma y versión.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("workout.progressionStep") private var progressionRaw = ProgressionStep.none.rawValue
    @State private var restTimer = RestTimer()
    @State private var signing = SigningExpiryMonitor.installed()
    @State private var lastExportAt = BackupService.lastExportAt

    private let healthMode = AppDependencies.shared.healthMode

    var body: some View {
        NavigationStack {
            GymForm {
                workoutSection
                backupSection
                healthSection
                signingSection
                aboutSection
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
            .refreshesSigningExpiry(signing)
            // Al volver de la copia, por si se acaba de exportar una.
            .onAppear { lastExportAt = BackupService.lastExportAt }
        }
    }

    // MARK: Secciones

    private var workoutSection: some View {
        Section {
            Picker(selection: progressionBinding) {
                ForEach(ProgressionStep.allCases) { step in
                    Text(step.displayName).tag(step)
                }
            } label: {
                Label("Sobrecarga progresiva", systemImage: "arrow.up.right")
            }

            Picker(selection: restBinding) {
                Text("Desactivado").tag(0)
                ForEach(RestCountdown.presets, id: \.self) { seconds in
                    Text(RestCountdown.label(seconds: seconds)).tag(seconds)
                }
            } label: {
                Label("Descanso entre series", systemImage: "timer")
            }
        } header: {
            Text("Entrenamiento")
        } footer: {
            Text("La sobrecarga se suma a lo que hiciste la última vez al rellenar las series. El descanso empieza al marcar cada serie con ✓ y avisa al terminar. Las dos se pueden cambiar también durante el entreno.")
        }
    }

    private var backupSection: some View {
        Section {
            NavigationLink {
                BackupView()
            } label: {
                LabeledContent {
                    if let lastExportAt {
                        Text(lastExportAt, format: .relative(presentation: .named))
                    } else {
                        Text("Nunca")
                    }
                } label: {
                    Label("Copia de seguridad", systemImage: "externaldrive")
                }
            }
        } header: {
            Text("Datos")
        } footer: {
            Text("Exportar y restaurar todos tus datos, y el atajo de copia diaria.")
        }
    }

    private var healthSection: some View {
        Section {
            LabeledContent {
                Text(healthModeText)
            } label: {
                Label("Conexión con Salud", systemImage: "heart")
            }

            if healthMode == .shortcuts {
                Button {
                    openURL(HealthShortcuts.runURL(HealthShortcuts.importName))
                } label: {
                    Label("Ejecutar «\(HealthShortcuts.importName)»", systemImage: "arrow.down.heart")
                }
                Button {
                    openURL(HealthShortcuts.runURL(HealthShortcuts.exportName))
                } label: {
                    Label("Ejecutar «\(HealthShortcuts.exportName)»", systemImage: "arrow.up.heart")
                }
            }

            NavigationLink {
                HealthDiagnosticsView()
            } label: {
                Label("Diagnóstico de Salud", systemImage: "stethoscope")
            }
        } header: {
            Text("Salud y Atajos")
        } footer: {
            if healthMode == .shortcuts {
                Text("Con Apple ID gratuito la app no puede hablar con Salud directamente: los datos van y vienen con estos dos atajos, que deben llamarse exactamente así.")
            }
        }
    }

    @ViewBuilder
    private var signingSection: some View {
        Section {
            if let expiration = signing.expiration {
                LabeledContent {
                    Text(SigningExpiryFormat.when(expiration, now: signing.now, calendar: .current))
                        .foregroundStyle(signing.status == .valid ? Color.secondary : Color.orange)
                } label: {
                    Label(signing.status == .expired ? "Caducó" : "Caduca", systemImage: "signature")
                }
                reminderRow
            } else {
                Label("Esta instalación no tiene fecha de caducidad (simulador, TestFlight o sin perfil).", systemImage: "signature")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Firma de la app")
        } footer: {
            if signing.expiration != nil {
                Text("Con Apple ID gratuito la firma dura 7 días. Reinstala el IPA con Sideloadly encima, sin borrar la app, y tus datos se conservan. Si quedan 2 días o menos, el aviso también sale en Entrenamiento.")
            }
        }
    }

    @ViewBuilder
    private var reminderRow: some View {
        switch signing.authorization {
        case nil:
            LabeledContent("Aviso del día antes", value: "Comprobando…")
        case .notDetermined?:
            Button {
                Task { await signing.requestPermission() }
            } label: {
                Label("Avisarme el día antes a las \(SigningExpiry.reminderHour):00", systemImage: "bell")
            }
        case .denied?:
            Button {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            } label: {
                LabeledContent {
                    Text("Notificaciones desactivadas")
                } label: {
                    Label("Aviso del día antes", systemImage: "bell.slash")
                }
            }
        case .some:
            LabeledContent {
                Text("Activado")
            } label: {
                Label("Aviso del día antes", systemImage: "bell")
            }
        }
    }

    private var aboutSection: some View {
        Section("Acerca de") {
            LabeledContent {
                Text(AppVersion.display)
                    .textSelection(.enabled)
            } label: {
                Label("Versión", systemImage: "info.circle")
            }
        }
    }

    // MARK: Ayudas

    private var progressionBinding: Binding<ProgressionStep> {
        Binding(
            get: { ProgressionStep(rawValue: progressionRaw) ?? .none },
            set: { progressionRaw = $0.rawValue }
        )
    }

    private var restBinding: Binding<Int> {
        Binding(get: { restTimer.duration }, set: { restTimer.setDuration($0) })
    }

    private var healthModeText: String {
        switch healthMode {
        case .healthKit: return "Directa"
        case .shortcuts: return "Con Atajos"
        case .unavailable: return "No disponible"
        }
    }
}

/// Versión y build de la app instalada. El build coincide con el número del IPA (ipa-N).
enum AppVersion {
    static let display: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (build \(build))"
    }()
}

#Preview {
    SettingsView()
}
