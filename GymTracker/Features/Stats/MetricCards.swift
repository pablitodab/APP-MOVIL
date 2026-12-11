import SwiftUI
import GymCore

/// Métricas del periodo en una rejilla de dos columnas: valor y diferencia con el periodo
/// anterior. Tocar una abre su gráfica (`MetricDetailView`).
struct MetricCardsSection: View {
    let values: PeriodMetricValues

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            if let notice = healthNotice {
                HealthNoticeView(notice: notice)
            }

            StatGrid {
                ForEach(StatsMetric.allCases) { metric in
                    NavigationLink(value: ProgressRoute.metric(metric)) {
                        MetricTile(metric: metric, values: values)
                    }
                    .buttonStyle(.plain)
                }
            }

            if values.period.isCurrent {
                Text("Las diferencias comparan los mismos días: lo que va de \(values.period.range.currentName) frente al mismo tramo del periodo anterior.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Spacing.xs)
            }
        }
    }

    private var healthNotice: HealthNotice? {
        switch values.health.state {
        case .unavailable:
            return .unavailable
        case .failed(let message):
            return .failed(message)
        case .loaded(let stats) where stats.period == values.period && stats.totals == .zero:
            return .noData
        default:
            return nil
        }
    }
}

/// Tarjeta pequeña, del mismo estilo que los récords de Cardio.
private struct MetricTile: View {
    let metric: StatsMetric
    let values: PeriodMetricValues

    var body: some View {
        let total = values.total(of: metric)
        VStack(alignment: .leading, spacing: 6) {
            Label(metric.title, systemImage: metric.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(metric.color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if values.isLoading(metric) {
                ProgressView()
                    .frame(height: 26, alignment: .leading)
            } else {
                Text(total.map { metric.format(raw: $0, calendar: values.calendar) } ?? "Sin datos")
                    .font(total == nil ? Font.subheadline : Font.title3.weight(.bold))
                    .foregroundStyle(total == nil ? Color.secondary : Color.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(height: 26, alignment: .leading)
            }

            changeLine
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .gymCard(padding: Theme.Spacing.m, radius: Theme.Radius.tile)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre la gráfica")
    }

    @ViewBuilder
    private var changeLine: some View {
        if let change = values.change(of: metric) {
            HStack(spacing: 3) {
                Image(systemName: change.direction.arrowSymbol)
                    .font(.system(size: 8, weight: .bold))
                Text(values.changeText(of: metric, change))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                Text(values.period.range.shortPreviousLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(change.direction.tint(neutral: metric.isNeutral))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            Text(values.detail(of: metric) ?? "Sin comparación")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

extension PeriodChange.Direction {
    var arrowSymbol: String {
        switch self {
        case .up: return "arrowtriangle.up.fill"
        case .down: return "arrowtriangle.down.fill"
        case .same: return "equal"
        }
    }

    /// Verde si sube y rojo si baja; gris si se mantiene o si la métrica es neutra.
    func tint(neutral: Bool) -> Color {
        if neutral { return .secondary }
        switch self {
        case .up: return .green
        case .down: return .red
        case .same: return .secondary
        }
    }
}

// MARK: - Avisos de Salud

enum HealthNotice {
    case unavailable
    case failed(String)
    case noData
}

struct HealthNoticeView: View {
    let notice: HealthNotice

    var body: some View {
        Label {
            Text(message)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(tint)
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }

    private var message: String {
        switch notice {
        case .unavailable:
            return "Salud no está disponible. Entrenos y tiempo salen de la app; pasos, distancia y calorías aparecerán cuando la app tenga acceso a Salud."
        case .failed(let message):
            return "No se pudieron leer los datos de Salud: \(message) Desliza hacia abajo para reintentar."
        case .noData:
            return "Salud no tiene datos en este periodo. Si debería tenerlos, revisa los permisos en Ajustes > Salud > Acceso a datos y dispositivos > GymTracker."
        }
    }

    private var icon: String {
        switch notice {
        case .unavailable, .noData: return "heart.slash"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch notice {
        case .unavailable, .noData: return .secondary
        case .failed: return .orange
        }
    }
}
