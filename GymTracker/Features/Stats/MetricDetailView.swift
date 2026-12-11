import SwiftUI
import Charts
import GymCore

/// Gráfica grande de una métrica en el periodo elegido. Tocar o arrastrar sobre una barra
/// muestra su valor.
struct MetricDetailView: View {
    let metric: StatsMetric
    let values: PeriodMetricValues

    @State private var selectedDate: Date?

    private var period: StatsPeriod { values.period }
    private var calendar: Calendar { values.calendar }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                chartCard
                if let change = values.change(of: metric) {
                    comparisonCard(change)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .background(Theme.screenBackground)
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Gráfica

    private struct ChartPoint: Identifiable {
        let start: Date
        let value: Double
        var id: Date { start }
    }

    private var points: [ChartPoint]? {
        values.bucketValues(of: metric).map { bucketValues in
            zip(period.buckets, bucketValues).map { ChartPoint(start: $0.start, value: $1) }
        }
    }

    private var selectedBucketIndex: Int? {
        selectedDate.flatMap { period.bucketIndex(for: $0) }
    }

    /// Sin selección todas las barras se ven igual; con selección se atenúan las demás.
    private func isHighlighted(_ point: ChartPoint) -> Bool {
        guard let selected = selectedBucketIndex else { return true }
        return period.bucketIndex(for: point.start) == selected
    }

    private var chartCard: some View {
        let points = points
        let total = values.total(of: metric)
        let hasData = (total ?? 0) > 0

        return VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            header
            Chart(points ?? []) { point in
                BarMark(
                    x: .value("Fecha", point.start, unit: period.range.bucketComponent, calendar: calendar),
                    y: .value(metric.title, point.value)
                )
                .foregroundStyle(metric.color.gradient)
                .cornerRadius(5)
                .opacity(isHighlighted(point) ? 1 : 0.35)
            }
            .chartXScale(domain: period.interval.start...period.interval.end)
            .chartXAxis {
                AxisMarks(values: axisDates) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: axisLabelStyle, centered: true)
                }
            }
            .chartXSelection(value: $selectedDate)
            .frame(height: 240)
            .overlay {
                if points == nil, values.isLoading(metric) {
                    ProgressView()
                } else if !hasData {
                    Text(metric.healthMetric == nil ? "Sin entrenos en este periodo" : "Sin datos de Salud")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .background(.thinMaterial, in: Capsule())
                }
            }
        }
        .gymCard()
    }

    private var header: some View {
        let headline: String
        let caption: String
        if let index = selectedBucketIndex, let raw = values.rawBucketValue(of: metric, at: index) {
            headline = raw > 0 || metric.healthMetric == nil ? metric.format(raw: raw, calendar: calendar) : "Sin datos"
            caption = StatsFormat.bucketTitle(period.buckets[index], range: period.range, calendar: calendar)
        } else if let raw = values.total(of: metric) {
            headline = metric.format(raw: raw, calendar: calendar)
            let periodTitle = StatsFormat.periodTitle(period, calendar: calendar)
            caption = values.detail(of: metric).map { "\(periodTitle) · \($0)" } ?? periodTitle
        } else {
            headline = "—"
            caption = StatsFormat.periodTitle(period, calendar: calendar)
        }

        return VStack(alignment: .leading, spacing: 2) {
            Label(metric.title, systemImage: metric.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(metric.color)
            Text(headline)
                .font(.largeTitle.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Fechas con etiqueta en el eje X, para que no se amontonen.
    private var axisDates: [Date] {
        let starts = period.buckets.map(\.start)
        let step = period.range == .month ? 7 : 1
        return stride(from: 0, to: starts.count, by: step).map { starts[$0] }
    }

    private var axisLabelStyle: Date.FormatStyle {
        switch period.range {
        case .week: return StatsFormat.dateStyle(.dateTime.weekday(.narrow), calendar: calendar)
        case .month: return StatsFormat.dateStyle(.dateTime.day().month(.abbreviated), calendar: calendar)
        case .year: return StatsFormat.dateStyle(.dateTime.month(.narrow), calendar: calendar)
        }
    }

    // MARK: - Comparación

    private func comparisonCard(_ change: PeriodChange) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text("Frente al periodo anterior")
                .font(.subheadline.weight(.semibold))
            HStack {
                comparisonValue(title: "Ahora", raw: change.current)
                Spacer()
                comparisonValue(title: "Antes", raw: change.previous)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Diferencia")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(values.changeText(of: metric, change))
                        .font(.headline)
                        .monospacedDigit()
                }
            }
            if period.isCurrent {
                Text("«Antes» suma los mismos días del periodo anterior que van de este.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .gymCard()
        .accessibilityElement(children: .combine)
    }

    private func comparisonValue(title: String, raw: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(metric.format(raw: raw, calendar: calendar))
                .font(.headline)
                .monospacedDigit()
        }
    }
}
