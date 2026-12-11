import SwiftUI
import GymCore

/// Apartado de Inicio sobre la caducidad de la firma: aviso cuando quedan 2 días o menos
/// (o ya ha caducado) y, mientras falte más, una invitación única a activar la
/// notificación del día antes. Sin fecha de caducidad no ocupa nada.
struct SigningExpirySection: View {
    let monitor: SigningExpiryMonitor

    @AppStorage("signingReminderOfferDismissed") private var offerDismissed = false

    var body: some View {
        if let expiration = monitor.expiration, let status = monitor.status {
            switch status {
            case .expiringSoon, .expired:
                Section {
                    SigningExpiryBanner(expiration: expiration, now: monitor.now, expired: status == .expired)
                        .plainListRow()
                }
            case .valid:
                if monitor.offersReminder && !offerDismissed {
                    Section {
                        SigningReminderOffer(
                            expiration: expiration,
                            onEnable: { Task { await monitor.requestPermission() } },
                            onDismiss: { withAnimation { offerDismissed = true } }
                        )
                        .plainListRow()
                    }
                }
            }
        }
    }
}

extension View {
    /// Actualiza el monitor al abrir la pantalla y cada vez que la app vuelve a primer plano.
    func refreshesSigningExpiry(_ monitor: SigningExpiryMonitor) -> some View {
        modifier(SigningExpiryRefresh(monitor: monitor))
    }
}

private struct SigningExpiryRefresh: ViewModifier {
    let monitor: SigningExpiryMonitor
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task { await monitor.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await monitor.refresh() } }
            }
    }
}

/// Aviso naranja: la firma caduca en breve o ya ha caducado.
private struct SigningExpiryBanner: View {
    let expiration: Date
    let now: Date
    let expired: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            IconBadge(systemImage: "exclamationmark.triangle.fill", tint: .orange)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(title)
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .gymCard()
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.5), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        expired
            ? "La firma ha caducado"
            : "La firma caduca \(SigningExpiryFormat.when(expiration, now: now, calendar: .current))"
    }

    private var message: String {
        expired
            ? "Reinstala el IPA con Sideloadly: sin una firma nueva, iOS no volverá a abrir la app. No la borres, instala encima."
            : "Reinstala el IPA con Sideloadly antes de esa hora para poder seguir abriendo la app. No la borres, instala encima."
    }
}

/// Invitación a activar la notificación del día antes. El permiso solo se pide al pulsar.
private struct SigningReminderOffer: View {
    let expiration: Date
    let onEnable: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                IconBadge(systemImage: "bell.badge.fill")
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("¿Te aviso antes de que caduque la firma?")
                        .font(.headline)
                    Text("Esta instalación caduca el \(expiration.formatted(date: .abbreviated, time: .shortened)). "
                         + "Te mando una notificación el día antes, a las \(SigningExpiry.reminderHour):00, para que reinstales a tiempo.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                Button("Ahora no", action: onDismiss)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 88, minHeight: 48)
                Button(action: onEnable) {
                    Label("Activar aviso", systemImage: "bell")
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }
            .buttonStyle(.borderless)
        }
        .gymCard()
    }
}

enum SigningExpiryFormat {
    /// «hoy a las 18:30», «mañana a las 9:05», «pasado mañana a las…» o «el 18 dic a las…».
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case ...0: return "hoy a las \(time)"
        case 1: return "mañana a las \(time)"
        case 2: return "pasado mañana a las \(time)"
        default: return "el \(date.formatted(.dateTime.day().month(.abbreviated))) a las \(time)"
        }
    }
}

#Preview("Caduca pronto") {
    let monitor = SigningExpiryMonitor(expiration: .now.addingTimeInterval(26 * 3600))
    return GymList { SigningExpirySection(monitor: monitor) }
}
