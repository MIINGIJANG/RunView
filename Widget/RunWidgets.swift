import WidgetKit
import SwiftUI

// MARK: - 타임라인

struct RunEntry: TimelineEntry {
    let date: Date
    let runs: [RunRecord]
    let weather: WeatherSnapshot?
    /// 앱이 마지막으로 HealthKit을 동기화한 시각 (한 번도 안 했으면 nil)
    var lastSync: Date? = SharedStore.runsUpdatedAt

    var summary: RunSummary { RunSummary.make(runs: runs, at: date) }
}

struct RunProvider: TimelineProvider {
    func placeholder(in context: Context) -> RunEntry {
        SampleData.entry(at: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (RunEntry) -> Void) {
        if context.isPreview {
            completion(SampleData.entry(at: .now))
        } else {
            completion(RunEntry(date: .now, runs: SharedStore.loadRuns(), weather: SharedStore.loadWeather()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RunEntry>) -> Void) {
        Task {
            let now = Date.now
            let weather = await Self.freshWeather(now: now)
            // 위젯은 HealthKit을 직접 읽지 않고, 앱이 App Group에 저장한 값만 씀
            let runs = SharedStore.loadRuns()

            // 화면이 바뀌는 시각(06·10·자정)마다 항목을 하나씩 만들어 둠
            var dates: [Date] = [now]
            let cal = Calendar.runCalendar
            for hour in [0, 6, 10] {
                if let next = cal.nextDate(after: now, matching: DateComponents(hour: hour, minute: 0),
                                           matchingPolicy: .nextTime),
                   next.timeIntervalSince(now) < 24 * 3600 {
                    dates.append(next)
                }
            }
            let entries = dates.sorted().map { RunEntry(date: $0, runs: runs, weather: weather) }

            // 30분마다 다시 요청 (날씨 갱신). 앱이 새 기록을 저장하면 즉시 reload 됨.
            let refresh = now.addingTimeInterval(30 * 60)
            completion(Timeline(entries: entries, policy: .after(refresh)))
        }
    }

    /// 저장된 날씨가 1시간보다 오래됐으면 Open-Meteo에서 새로 받아 저장
    static func freshWeather(now: Date) async -> WeatherSnapshot? {
        let cached = SharedStore.loadWeather()
        if let cached, now.timeIntervalSince(cached.fetchedAt) < 3600 {
            return cached
        }
        let coord = SharedStore.coordinate
        do {
            let fresh = try await WeatherClient.fetch(latitude: coord.latitude, longitude: coord.longitude)
            SharedStore.saveWeather(fresh)
            return fresh
        } catch {
            return cached
        }
    }
}

// MARK: - 위젯 화면

// 배경은 모두 containerBackground 안에만 둬요 → 스탠바이에서 시스템이 배경을 지우고 검은 화면 위에 내용만 보여줘요.

struct StatsWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        StatsView(summary: entry.summary, date: entry.date, palette: .make(mode), lastSync: entry.lastSync)
            .containerBackground(for: .widget) { RunPalette.day.background }
    }
}

struct WeatherWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        WeatherView(weather: entry.weather, date: entry.date,
                    ranToday: entry.summary.today != nil, palette: .make(mode))
            .containerBackground(for: .widget) { RunPalette.day.background }
    }
}

struct DashboardWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let palette = RunPalette.make(mode)
        HStack(spacing: 16) {
            StatsView(summary: entry.summary, date: entry.date, palette: palette, lastSync: entry.lastSync)
            Rectangle().fill(palette.tertiary).frame(width: 1)
            WeatherView(weather: entry.weather, date: entry.date,
                        ranToday: entry.summary.today != nil, palette: palette)
        }
        .containerBackground(for: .widget) { RunPalette.day.background }
    }
}

// MARK: - 위젯 정의
// 스탠바이 화면은 작은(systemSmall) 위젯 두 개를 좌우로 보여줘요.
// 왼쪽 스택에 "러닝 거리", 오른쪽 스택에 "러닝 날씨"를 넣으면 돼요.

struct RunStatsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunStatsWidget", provider: RunProvider()) { entry in
            StatsWidgetView(entry: entry)
        }
        .configurationDisplayName("러닝 거리")
        .description("러닝 전엔 이번 달·이번 주 누적, 달리고 오면 오늘 기록")
        .supportedFamilies([.systemSmall])   // 스탠바이는 systemSmall만 써요
        .containerBackgroundRemovable(true)  // 기본값이지만 명시 (false면 스탠바이 갤러리에서 빠짐)
    }
}

struct RunWeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunWeatherWidget", provider: RunProvider()) { entry in
            WeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("러닝 날씨")
        .description("아침 기온·체감온도·바람·비 확률")
        .supportedFamilies([.systemSmall])   // 스탠바이는 systemSmall만 써요
        .containerBackgroundRemovable(true)  // 기본값이지만 명시 (false면 스탠바이 갤러리에서 빠짐)
    }
}

struct RunDashboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunDashboardWidget", provider: RunProvider()) { entry in
            DashboardWidgetView(entry: entry)
        }
        .configurationDisplayName("러닝 대시보드")
        .description("거리와 날씨를 한 번에 (홈 화면용)")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct RunWidgetBundle: WidgetBundle {
    var body: some Widget {
        RunStatsWidget()
        RunWeatherWidget()
        RunDashboardWidget()
    }
}

// MARK: - 미리보기

extension SampleData {
    static func entry(at date: Date, ranToday: Bool = false) -> RunEntry {
        RunEntry(date: date, runs: runs(ranToday: ranToday, reference: date),
                 weather: weather(reference: date), lastSync: date)
    }
}

#Preview("거리 · 러닝 전", as: .systemSmall) {
    RunStatsWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 7), ranToday: false)
}

#Preview("거리 · 러닝 후", as: .systemSmall) {
    RunStatsWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

#Preview("날씨 · 저녁", as: .systemSmall) {
    RunWeatherWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 22), ranToday: false)
}
