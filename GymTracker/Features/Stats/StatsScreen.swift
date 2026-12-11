import SwiftUI
import Combine
import SwiftData
import GymCore
import GymData

/// Pestaña "Progreso": periodo semanal, mensual o anual con su calendario, métricas frente
/// al periodo anterior, mapa de músculos e historial de entrenamientos.
///
/// - Calendario, racha, entrenos y tiempo: entrenamientos terminados de la app (SwiftData).
/// - Pasos, distancia, minutos de ejercicio y calorías: de Salud vía `HealthService`.
/// - Músculos: series efectivas de la app y músculos del catálogo.
struct StatsScreen: View {
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt)
    private var finishedWorkouts: [Workout]
    @Query private var muscleRows: [ExerciseMuscles]
    @Query private var kindRows: [ExerciseKindSetting]

    @Environment(\.healthService) private var healthService
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var health = HealthStatsLoader()
    @State private var range: StatsRange = .week
    @State private var offset = 0
    @State private var path = NavigationPath()

    private let calendar = GymCalendar.make()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 20) {
                        Picker("Periodo", selection: rangeSelection) {
                            ForEach(StatsRange.allCases) { range in
                                Text(range.title).tag(range)
                            }
                        }
                        .pickerStyle(.segmented)

                        if let period = currentPeriod {
                            TrainingCalendarCard(
                                period: period,
                                workoutDates: finishedWorkouts.map(\.startedAt),
                                calendar: calendar,
                                onPrevious: { offset -= 1 },
                                onNext: { offset = min(0, offset + 1) },
                                onSelectMonth: showMonth
                            )

                            MetricCardsSection(values: metricValues(in: period))
                                .task(id: period.interval) {
                                    await health.load(period: period, service: healthService, calendar: calendar)
                                }

                            MuscleSetsCard(stats: muscleSets(in: period), calendar: calendar)
                                .id(Self.muscleSetsAnchor)

                            PeriodWorkoutsCard(
                                workouts: Array(finishedWorkouts.filter { period.interval.contains($0.startedAt) }.reversed()),
                                totalCount: finishedWorkouts.count
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                    .animation(.snappy(duration: 0.25), value: range)
                }
                #if DEBUG
                .task {
                    if let raw = ScreenshotMode.statsRange, let initial = StatsRange(rawValue: raw) { range = initial }
                    if let raw = ScreenshotMode.openMetric, let metric = StatsMetric(rawValue: raw), path.isEmpty {
                        path.append(ProgressRoute.metric(metric))
                    }
                    guard ScreenshotMode.scrollsToMuscleSets else { return }
                    // Tras el primer layout; si no, `scrollTo` no encuentra la tarjeta.
                    try? await Task.sleep(for: .milliseconds(500))
                    scroller.scrollTo(Self.muscleSetsAnchor, anchor: .bottom)
                }
                #endif
            }
            .background(Theme.screenBackground)
            .navigationDestination(for: ProgressRoute.self) { route in
                switch route {
                case .metric(let metric):
                    if let period = currentPeriod {
                        MetricDetailView(metric: metric, values: metricValues(in: period))
                    }
                case .history:
                    WorkoutHistoryScreen()
                }
            }
            .workoutRouteDestinations(path: $path)
            .navigationTitle("Progreso")
            .toolbar {
                if healthService is ShortcutsHealthService {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            openURL(HealthShortcuts.runURL(HealthShortcuts.importName))
                        } label: {
                            Label("Actualizar desde Salud", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
            }
            .settingsButton()
            .refreshable { await reloadHealth() }
            // Modo Atajos: los datos llegan cuando el atajo termina (con la app abierta o al volver a ella).
            .onReceive(NotificationCenter.default.publisher(for: .healthBridgeDidChange)) { _ in
                Task { await reloadHealth() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, healthService is ShortcutsHealthService {
                    Task { await reloadHealth() }
                }
            }
        }
    }

    private var currentPeriod: StatsPeriod? {
        StatsPeriod(range: range, offset: offset, now: .now, calendar: calendar)
    }

    private func reloadHealth() async {
        guard let period = currentPeriod else { return }
        await health.load(period: period, service: healthService, calendar: calendar)
    }

    /// Desde la vista anual: abre el mes tocado.
    private func showMonth(_ monthStart: Date) {
        let now = Date.now
        guard
            let thisMonth = calendar.dateInterval(of: .month, for: now)?.start,
            let months = calendar.dateComponents([.month], from: thisMonth, to: monthStart).month,
            months <= 0
        else { return }
        range = .month
        offset = months
    }

    /// Al cambiar de rango se vuelve al periodo actual.
    private var rangeSelection: Binding<StatsRange> {
        Binding(get: { range }, set: { newValue in
            range = newValue
            offset = 0
        })
    }

    private func metricValues(in period: StatsPeriod) -> PeriodMetricValues {
        let spans = workoutSpans
        let now = Date.now
        let previousTraining = period.previous(now: now, calendar: calendar)
            .flatMap { period.comparableInterval(of: $0, now: now, calendar: calendar) }
            .map { TrainingTotals(workouts: spans, in: $0) }
        return PeriodMetricValues(
            period: period,
            training: TrainingPeriodStats(period: period, workouts: spans, calendar: calendar),
            previousTraining: previousTraining,
            health: health,
            calendar: calendar
        )
    }

    private static let muscleSetsAnchor = "muscleSets"

    private func muscleSets(in period: StatsPeriod) -> MuscleSetStats {
        let musclesByDefinition = ExerciseMuscles.byDefinition(muscleRows)
        let kinds = ExerciseKindSetting.byDefinition(kindRows)
        let entries = finishedWorkouts
            .filter { period.interval.contains($0.startedAt) }
            .flatMap { $0.muscleSetEntries(musclesByDefinition: musclesByDefinition, kinds: kinds) }
        return MuscleSetStats(
            period: period,
            entries: entries,
            trackingStart: finishedWorkouts.first?.startedAt,
            now: .now,
            calendar: calendar
        )
    }

    private var workoutSpans: [WorkoutSpan] {
        finishedWorkouts.compactMap { workout in
            guard let end = workout.endedAt else { return nil }
            return WorkoutSpan(start: workout.startedAt, end: end, estimatedActiveKcal: workout.estimatedActiveKcal)
        }
    }
}

#Preview("Con Salud") {
    StatsScreen()
        .modelContainer(PreviewData.container)
        .environment(\.healthService, StatsPreviewData.healthService)
        .environment(WorkoutLauncher())
}

#Preview("Sin Salud") {
    StatsScreen()
        .modelContainer(PreviewData.container)
        .environment(WorkoutLauncher())
}
