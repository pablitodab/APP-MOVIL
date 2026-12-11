import SwiftUI
import Charts
import GymCore

/// Tarjetas de métricas del periodo: valor, diferencia con el periodo anterior y minigráfica.
/// Tocar una abre su gráfica grande (`MetricDetailView`).
struct MetricCardsSection: View {
    let values: PeriodMetricValues

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            if let notice = healthNotice {
                HealthNoticeView(notice: notice)
            }

            ForEach(StatsMetric.allCases) { metric in
                NavigationLink(value: ProgressRoute.metric(metric)) {
                    MetricSummaryCard(metric: metric, values: values)
                }
                .buttonStyle(.plain)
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

private struct MetricSummaryCard: View {
    let metric: StatsMetric
    let values: PeriodMetricValues

    var body: some View {
        let total = values.total(of: metric)
        HStack(alignment: .center, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: 4) {
                Label(metric.title, systemImage: metric.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(metric.color)
                    .lineLimit(1)

                if values.isLoading(metric) {
                    ProgressView()
                        .frame(height: 30)
                } else {
                    Text(total.map { metric.format(raw: $0, calendar: values.calendar) } ?? "Sin datos")
                        .font(total == nil ? Font.body : Font.title2.weight(.bold))
                        .foregroundStyle(total == nil ? Color.secondary : Color.primary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(height: 30, alignment: .leading)
                        .contentTransition(.numericText())
                }

                changeLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            MiniBarChart(values: values.bucketValues(of: metric) ?? [], color: metric.color)
                .frame(width: 112, height: 48)
                .accessibilityHidden(true)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .gymCard(padding: Theme.Spacing.m + 2, radius: Theme.Radius.tile)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre la gráfica")
    }

    @ViewBuilder
    private var changeLine: some View {
        if let change = values.change(of: metric) {
            HStack(spacing: 4) {
                Image(systemName: arrow(change.direction))
                    .font(.caption2.weight(.bold))
                Text(values.changeText(of: metric, change))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Text(values.period.range.previousLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(tint(change.direction))
        } else {
            Text(values.detail(of: metric) ?? " ")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func arrow(_ direction: PeriodChange.Direction) -> String {
        switch direction {
        case .up: return "arrowtriangle.up.fill"
        case .down: return "arrowtriangle.down.fill"
        case .same: return "equal"
        }
    }

    private func tint(_ direction: PeriodChange.Direction) -> Color {
        if metric.isNeutral { return .secondary }
        switch direction {
        case .up: return .green
        case .down: return .red
        case .same: return .secondary
        }
    }
}

/// Barras pequeñas sin ejes; la más alta llega arriba.
private struct MiniBarChart: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { item in
            BarMark(
                x: .value("Barra", item.offset),
                y: .value("Valor", item.element),
                width: .ratio(0.7)
            )
            .foregroundStyle(item.element > 0 ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Theme.fieldBackground))
            .cornerRadius(2)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXScale(domain: -0.5...(Double(max(values.count, 1)) - 0.5))
        // Con todo a 0, las barras vacías se dibujan como una línea base fina.
        .chartYScale(domain: 0...max(values.max() ?? 0, 1e-6))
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
