import SwiftUI
import SwiftData
import Charts
import GymCore
import GymData

/// Historial y progresión de un ejercicio: récords, gráfica, comparación de sesiones
/// y todas las sesiones en las que se hizo.
struct ExerciseHistoryView: View {
    let definition: ExerciseDefinition
    /// `false` dentro del registro en vivo, donde no hay navegación al detalle de entrenamientos.
    let linksToWorkouts: Bool

    enum Metric: String, CaseIterable, Identifiable {
        case topSet = "Peso máx."
        case oneRepMax = "1RM est."
        case volume = "Volumen"
        case longestSet = "Serie más larga"
        case totalTime = "Tiempo total"
        case maxReps = "Reps máx."
        case topLoad = "Carga máx."
        case totalReps = "Reps totales"
        var id: String { rawValue }

        /// Métricas de la gráfica para cada tipo de ejercicio (la primera es la de por defecto).
        static func options(for kind: ExerciseKind) -> [Metric] {
            switch kind {
            case .weightReps: return [.topSet, .oneRepMax, .volume]
            case .duration: return [.longestSet, .totalTime]
            case .bodyweight: return [.maxReps, .totalReps, .topLoad]
            }
        }

        var unit: String {
            switch self {
            case .topSet, .oneRepMax, .volume, .topLoad: return "kg"
            case .longestSet, .totalTime: return "s"
            case .maxReps, .totalReps: return "reps"
            }
        }

        func value(_ stats: ExerciseSessionStats, samples: [SetSample]) -> Double? {
            guard !stats.isEmpty else { return nil }
            switch self {
            case .topSet, .topLoad: return stats.topSet?.weightKg
            case .oneRepMax: return stats.estimatedOneRepMaxKg
            case .volume: return stats.volumeKg
            case .longestSet: return stats.topSet.map { Double($0.reps) }
            case .totalTime: return Double(stats.totalSeconds)
            case .maxReps: return samples.filter(\.isWorkingSet).map(\.reps).max().map(Double.init)
            case .totalReps: return Double(stats.totalReps)
            }
        }
    }

    /// `nil` hasta que el usuario elige: entonces se usa la primera del tipo de ejercicio.
    @State private var chosenMetric: Metric?
    @State private var baselineID: UUID? = nil
    @State private var currentID: UUID? = nil
    @State private var editing = false
    @Query private var muscleRows: [ExerciseMuscles]
    @Query private var kindRows: [ExerciseKindSetting]

    init(definition: ExerciseDefinition, linksToWorkouts: Bool) {
        self.definition = definition
        self.linksToWorkouts = linksToWorkouts
        let id = definition.id
        _muscleRows = Query(filter: #Predicate<ExerciseMuscles> { $0.definitionID == id })
        _kindRows = Query(filter: #Predicate<ExerciseKindSetting> { $0.definitionID == id })
    }

    private var kind: ExerciseKind { kindRows.first?.kind ?? .weightReps }

    private var metric: Metric {
        let options = Metric.options(for: kind)
        if let chosenMetric, options.contains(chosenMetric) { return chosenMetric }
        return options[0]
    }

    var body: some View {
        let entries = definition.completedEntries
        GymList {
            musclesSection
            if kind != .weightReps {
                Section {
                    Label(kind.displayName, systemImage: kind.systemImage)
                        .font(.subheadline.weight(.semibold))
                } header: {
                    Text("Tipo")
                } footer: {
                    Text(kind.explanation)
                }
            }
            if entries.isEmpty {
                ContentUnavailableView(
                    "Sin sesiones terminadas",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("Cuando termines un entrenamiento con este ejercicio verás aquí su progresión.")
                )
            } else {
                recordsSection(entries)
                chartSection(entries)
                if entries.count >= 2 {
                    comparisonSection(entries)
                }
                sessionsSection(entries)
            }
        }
        .navigationTitle(definition.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Editar") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            ExerciseFormSheet(mode: .edit(definition))
        }
    }

    // MARK: Secciones

    /// Músculos que trabaja; si no tiene (ejercicios de antes), invita a elegirlos.
    @ViewBuilder
    private var musclesSection: some View {
        let muscles = ExerciseMuscles.byDefinition(muscleRows)[definition.id] ?? []
        Section {
            if muscles.isEmpty {
                Button {
                    editing = true
                } label: {
                    Label("Elegir los músculos que trabaja", systemImage: "figure.strengthtraining.traditional")
                }
            } else {
                Button {
                    editing = true
                } label: {
                    HStack(spacing: Theme.Spacing.m) {
                        IconBadge(systemImage: "figure.strengthtraining.traditional")
                        Text(MuscleGroup.summary(muscles))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                }
                .accessibilityHint("Editar el ejercicio")
            }
        } header: {
            Text("Músculos")
        }
    }

    private func recordsSection(_ entries: [WorkoutExercise]) -> some View {
        let kind = self.kind
        let sessions = entries.map { ExerciseSessionStats(sets: $0.samples(kind: kind)) }
        let records = ExerciseRecords(sessions: sessions)
        return Section {
            StatGrid {
                switch kind {
                case .weightReps:
                    StatTile(
                        title: "Serie más pesada",
                        value: records.heaviestSet.map(WorkoutFormat.set) ?? "—",
                        systemImage: "trophy.fill",
                        tint: .orange
                    )
                    StatTile(
                        title: "Mejor 1RM est.",
                        value: records.bestEstimatedOneRepMaxKg.map { WorkoutFormat.weight($0.rounded()) } ?? "—",
                        systemImage: "bolt.fill"
                    )
                    StatTile(
                        title: "Mayor volumen",
                        value: records.bestSessionVolumeKg.map(WorkoutFormat.volume) ?? "—",
                        systemImage: "scalemass",
                        tint: .purple,
                        detail: "En una sesión"
                    )
                case .duration:
                    StatTile(
                        title: "Serie más larga",
                        value: records.longestSetSeconds.map(WorkoutFormat.seconds) ?? "—",
                        systemImage: "trophy.fill",
                        tint: .orange
                    )
                    StatTile(
                        title: "Más tiempo",
                        value: sessions.map(\.totalSeconds).max().flatMap { $0 > 0 ? WorkoutFormat.seconds($0) : nil } ?? "—",
                        systemImage: "stopwatch",
                        tint: .purple,
                        detail: "En una sesión"
                    )
                case .bodyweight:
                    StatTile(
                        title: "Más reps",
                        value: records.mostBodyweightReps.map { "\($0) reps" } ?? "—",
                        systemImage: "trophy.fill",
                        tint: .orange,
                        detail: "Sin asistencia"
                    )
                    StatTile(
                        title: "Mejor carga",
                        value: records.heaviestSet.map(WorkoutFormat.set) ?? "—",
                        systemImage: "bolt.fill",
                        detail: "Más lastre o menos asistencia"
                    )
                    StatTile(
                        title: "Mejor sesión",
                        value: sessions.map(\.totalReps).max().flatMap { $0 > 0 ? "\($0) reps" : nil } ?? "—",
                        systemImage: "number",
                        tint: .purple,
                        detail: "Repeticiones totales"
                    )
                }
                StatTile(
                    title: "Sesiones",
                    value: "\(records.sessionCount)",
                    systemImage: "calendar",
                    tint: .teal,
                    detail: " "
                )
            }
            .plainListRow(vertical: Theme.Spacing.s)
        } header: {
            Text("Récords")
        }
    }

    private struct Point: Identifiable {
        let id: UUID
        let date: Date
        let value: Double
    }

    private func points(_ entries: [WorkoutExercise]) -> [Point] {
        let kind = self.kind
        let metric = self.metric
        return entries.reversed().compactMap { entry in
            guard let date = entry.performedAt else { return nil }
            let samples = entry.samples(kind: kind)
            let value = metric.value(ExerciseSessionStats(sets: samples), samples: samples)
            return value.map { Point(id: entry.id, date: date, value: $0) }
        }
    }

    private func chartSection(_ entries: [WorkoutExercise]) -> some View {
        let data = points(entries)
        return Section {
            Picker("Métrica", selection: Binding(get: { metric }, set: { chosenMetric = $0 })) {
                ForEach(Metric.options(for: kind)) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if data.isEmpty {
                Text(metric == .oneRepMax
                     ? "No hay datos para esta métrica (las series de más de \(OneRepMax.maximumReps) reps no estiman 1RM)."
                     : "No hay datos para esta métrica.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Chart(data) { point in
                    LineMark(
                        x: .value("Fecha", point.date, unit: .day),
                        y: .value("Valor", point.value)
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.accentColor.gradient)
                    PointMark(
                        x: .value("Fecha", point.date, unit: .day),
                        y: .value("Valor", point.value)
                    )
                    .symbolSize(50)
                    .foregroundStyle(Color.accentColor)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxisLabel(metric.unit)
                .frame(height: 200)
                .padding(.vertical, 8)
            }
        } header: {
            Text("Progresión")
        } footer: {
            switch kind {
            case .weightReps:
                Text("Peso máx.: serie efectiva más pesada de cada sesión. 1RM est.: fórmula de Epley. Los calentamientos no cuentan.")
            case .duration:
                Text("Segundos de la serie más larga y suma de todas las series de cada sesión. Los calentamientos no cuentan.")
            case .bodyweight:
                Text("Reps máx.: la serie con más repeticiones de cada sesión. Carga máx.: lastre (+) o asistencia (−) de la serie más difícil. Los calentamientos no cuentan.")
            }
        }
    }

    private func comparisonSection(_ entries: [WorkoutExercise]) -> some View {
        let current = entries.first { $0.id == currentID } ?? entries[0]
        let baseline = entries.first { $0.id == baselineID } ?? entries[1]
        let kind = self.kind
        let a = ExerciseSessionStats(sets: baseline.samples(kind: kind))
        let b = ExerciseSessionStats(sets: current.samples(kind: kind))
        return Section {
            sessionPicker("A", entries: entries, selection: Binding(
                get: { baselineID ?? entries[1].id },
                set: { baselineID = $0 }
            ))
            sessionPicker("B", entries: entries, selection: Binding(
                get: { currentID ?? entries[0].id },
                set: { currentID = $0 }
            ))
            switch kind {
            case .weightReps:
                ComparisonRow(
                    title: "Serie más pesada",
                    metric: MetricComparison(baseline: a.topSet?.weightKg, current: b.topSet?.weightKg),
                    kind: .weight,
                    higherIsBetter: true
                )
                ComparisonRow(
                    title: "1RM estimado",
                    metric: MetricComparison(baseline: a.estimatedOneRepMaxKg, current: b.estimatedOneRepMaxKg),
                    kind: .weight,
                    higherIsBetter: true
                )
                ComparisonRow(
                    title: "Volumen",
                    metric: MetricComparison(baseline: a.volumeKg, current: b.volumeKg),
                    kind: .volume,
                    higherIsBetter: true
                )
            case .duration:
                ComparisonRow(
                    title: "Serie más larga",
                    metric: MetricComparison(baseline: a.topSet.map { Double($0.reps) }, current: b.topSet.map { Double($0.reps) }),
                    kind: .preciseDuration,
                    higherIsBetter: true
                )
                ComparisonRow(
                    title: "Tiempo total",
                    metric: MetricComparison(baseline: Double(a.totalSeconds), current: Double(b.totalSeconds)),
                    kind: .preciseDuration,
                    higherIsBetter: true
                )
            case .bodyweight:
                ComparisonRow(
                    title: "Carga de la mejor serie",
                    metric: MetricComparison(baseline: a.topSet?.weightKg, current: b.topSet?.weightKg),
                    kind: .weight,
                    higherIsBetter: true
                )
            }
            ComparisonRow(
                title: "Series efectivas",
                metric: MetricComparison(baseline: Double(a.workingSets), current: Double(b.workingSets)),
                kind: .count,
                higherIsBetter: nil
            )
            if kind != .duration {
                ComparisonRow(
                    title: "Repeticiones",
                    metric: MetricComparison(baseline: Double(a.totalReps), current: Double(b.totalReps)),
                    kind: .count,
                    higherIsBetter: true
                )
            }
        } header: {
            Text("Comparar sesiones")
        } footer: {
            Text("Por defecto, la última sesión (B) frente a la anterior (A).")
        }
    }

    private func sessionPicker(_ title: String, entries: [WorkoutExercise], selection: Binding<UUID>) -> some View {
        Picker(title, selection: selection) {
            ForEach(entries) { entry in
                Text(entry.performedAt.map(WorkoutFormat.day) ?? "—").tag(entry.id)
            }
        }
    }

    private func sessionsSection(_ entries: [WorkoutExercise]) -> some View {
        Section("Sesiones") {
            ForEach(entries) { entry in
                if linksToWorkouts, let workout = entry.workout {
                    NavigationLink(value: WorkoutRoute.workout(workout)) {
                        SessionRow(entry: entry, kind: kind)
                    }
                } else {
                    SessionRow(entry: entry, kind: kind)
                }
            }
        }
    }
}

private struct SessionRow: View {
    let entry: WorkoutExercise
    let kind: ExerciseKind

    var body: some View {
        let samples = entry.samples(kind: kind)
        let stats = ExerciseSessionStats(sets: samples)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.performedAt.map(WorkoutFormat.day) ?? "—")
                    .font(.subheadline.weight(.semibold))
                Text(entry.workout?.displayTitle ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if stats.totalSeconds > 0 {
                    Text(WorkoutFormat.seconds(stats.totalSeconds))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if stats.volumeKg > 0 {
                    Text(WorkoutFormat.volume(stats.volumeKg))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(WorkoutFormat.sets(samples, limit: 10))
                .font(.callout)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}
