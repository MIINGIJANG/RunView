import WidgetKit
import SwiftUI

// MARK: - 타임라인

struct RunEntry: TimelineEntry {
    let date: Date
    let runs: [RunRecord]
    /// 앱이 마지막으로 HealthKit을 동기화한 시각 (한 번도 안 했으면 nil)
    var lastSync: Date? = SharedStore.runsUpdatedAt
    /// 앱이 저장해 둔 최근 경로들 (어제·오늘)
    var routes: [RunRoute] = SharedStore.loadRoutes()

    var summary: RunSummary { RunSummary.make(runs: runs, at: date) }
    /// 지난 러닝의 경로 (실내 러닝이면 nil)
    var lastRoute: RunRoute? { RunRoute.find(for: summary.lastRun, in: routes) }
}

struct RunProvider: TimelineProvider {
    func placeholder(in context: Context) -> RunEntry {
        SampleData.entry(at: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (RunEntry) -> Void) {
        if context.isPreview {
            completion(SampleData.entry(at: .now))
        } else {
            completion(RunEntry(date: .now, runs: SharedStore.loadRuns()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RunEntry>) -> Void) {
        let now = Date.now
        do {
            // 위젯은 HealthKit을 직접 읽지 않고, 앱이 App Group에 저장한 값만 씀
            let runs = SharedStore.loadRuns()
            let routes = SharedStore.loadRoutes()

            // 자정에 날짜("오늘" → 날짜, 새 달)가 바뀌므로 그때 항목을 하나 더 만들어 둠
            var dates: [Date] = [now]
            if let midnight = Calendar.runCalendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0),
                                                            matchingPolicy: .nextTime) {
                dates.append(midnight)
            }
            let entries = dates.map { RunEntry(date: $0, runs: runs, routes: routes) }

            // 1시간마다 다시 읽음 (백그라운드에서 저장된 기록 반영). 앱이 새 기록을 저장하면 즉시 reload 됨.
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(60 * 60))))
        }
    }

}

// MARK: - 위젯 화면

// 배경은 모두 containerBackground 안에만 둬요 → 스탠바이에서 시스템이 배경을 지우고 검은 화면 위에 내용만 보여줘요.

struct StatsWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch family {
        default:
            // 큰 위젯은 작은 위젯을 2.25배로 (글꼴·칸·선 굵기를 같이 키워요)
            let scale: CGFloat = family == .systemLarge ? 2.25 : 1   // 큰 위젯은 내용을 2.25배로
            StatsView(summary: entry.summary, date: entry.date, palette: .make(mode, scheme), lastSync: entry.lastSync)
                .padding(RunPalette.widgetPadding * scale)
                .environment(\.runScale, scale)
                .containerBackground(for: .widget) { (scheme == .light ? RunPalette.light : RunPalette.day).background }
        }
    }
}

struct LastRunWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch family {
        default:
            let scale: CGFloat = family == .systemLarge ? 2.25 : 1   // 큰 위젯은 내용을 2.25배로
            LastRunView(run: entry.summary.lastRun, route: entry.lastRoute, date: entry.date,
                        palette: .make(mode, scheme), lastSync: entry.lastSync)
                .padding(RunPalette.widgetPadding * scale)
                .environment(\.runScale, scale)
                .containerBackground(for: .widget) { (scheme == .light ? RunPalette.light : RunPalette.day).background }
        }
    }
}

/// 지난 러닝 + 누적을 한 위젯에: 중간 크기는 왼쪽 누적·오른쪽 지난 러닝, 특대형은 위 누적·아래 지난 러닝
struct DashboardWidgetView: View {
    let entry: RunEntry
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // 내용은 Shared/CombinedRunView.swift (앱 화면과 같이 써요)
        CombinedRunView(layout: isExtraLarge ? .extraLarge : .medium,
                        summary: entry.summary, route: entry.lastRoute, date: entry.date,
                        palette: RunPalette.make(mode, scheme), lastSync: entry.lastSync)
        .containerBackground(for: .widget) { (scheme == .light ? RunPalette.light : RunPalette.day).background }
    }

    /// 특대형이면 위 누적·아래 지난 러닝. 아이패드는 systemExtraLarge, 아이폰(iOS 27+)은 세로형 systemExtraLargePortrait
    private var isExtraLarge: Bool {
        if family == .systemExtraLarge { return true }
        #if compiler(>=6.4)   // Xcode 27(Swift 6.4) SDK부터 이 크기가 있어요. 이전 Xcode에서도 컴파일되게
        if #available(iOS 27.0, *), family == .systemExtraLargePortrait { return true }
        #endif
        return false
    }
}

/// RunView 위젯 크기: 중간, 아이패드 특대형, 아이폰 세로 특대형(iOS 27+)
private var dashboardFamilies: [WidgetFamily] {
    var families: [WidgetFamily] = [.systemMedium, .systemExtraLarge]
    #if compiler(>=6.4)
    if #available(iOS 27.0, *) { families.append(.systemExtraLargePortrait) }
    #endif
    return families
}

// MARK: - 위젯 정의
// 어디에 쓰나요
// - 아이폰·듀오: 홈 화면(작은 162·중간 342×162·큰 342×358·특대형 342×554는 iOS 27+), 스탠바이(작은 위젯 두 개 좌우)
// - 아이패드(iPadOS 17+): 홈 화면(특대형 포함)
// - 맥(macOS 14+): 아이폰 위젯을 맥 바탕화면·알림 센터에 그대로 띄워요 (데이터는 아이폰에서 와요)
// 스탠바이는 왼쪽 스택에 "누적 러닝", 오른쪽 스택에 "지난 러닝"을 넣으면 돼요.
// 홈 화면: 작은·큰 = 지난 러닝, 누적 러닝 각각 / 중간·특대형 = "RunView" 한 위젯에 둘 다

/// 홈 화면 작은·큰 위젯 (작은 위젯은 스탠바이에도 나와요)
// 잠금 화면 위젯(accessory)은 첫 출시에서 빼고 나중에 업데이트로 추가해요 (코드는 Later/LockScreen에 보관)
private let homeScreen: [WidgetFamily] = [.systemSmall, .systemLarge]

struct RunStatsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunStatsWidget", provider: RunProvider()) { entry in
            StatsWidgetView(entry: entry)
        }
        .configurationDisplayName(Text(WidgetInfo.stats.name))
        .contentMarginsDisabled()            // 기본 여백(약 16pt) 대신 10pt만 둬서 내용을 크게
        .description(Text(WidgetInfo.stats.description))
        .supportedFamilies(homeScreen)   // 스탠바이는 systemSmall을 써요
        .containerBackgroundRemovable(true)  // 기본값이지만 명시 (false면 스탠바이 갤러리에서 빠짐)
    }
}

struct RunLastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunLastWidget", provider: RunProvider()) { entry in
            LastRunWidgetView(entry: entry)
        }
        .configurationDisplayName(Text(WidgetInfo.last.name))
        .contentMarginsDisabled()
        .description(Text(WidgetInfo.last.description))
        .supportedFamilies(homeScreen)
        .containerBackgroundRemovable(true)
    }
}

struct RunDashboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunDashboardWidget", provider: RunProvider()) { entry in
            DashboardWidgetView(entry: entry)
        }
        .configurationDisplayName(Text(WidgetInfo.dashboard.name))
        .contentMarginsDisabled()
        .description(Text(WidgetInfo.dashboard.description))
        .supportedFamilies(dashboardFamilies)
    }
}

@main
struct RunWidgetBundle: WidgetBundle {
    var body: some Widget {
        RunStatsWidget()
        RunLastWidget()
        RunDashboardWidget()
    }
}

// MARK: - 미리보기

extension SampleData {
    static func entry(at date: Date, ranToday: Bool = false) -> RunEntry {
        RunEntry(date: date, runs: runs(ranToday: ranToday, reference: date),
                 lastSync: date, routes: routes(reference: date))
    }
}

#Preview("누적", as: .systemSmall) {
    RunStatsWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

// 두 항목을 이어 두면 Xcode 미리보기에서 어제 러닝 → 오늘 러닝으로 바뀔 때 경로가 나타나는 모습을 볼 수 있어요
#Preview("지난 러닝 · 새 기록", as: .systemSmall) {
    RunLastWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 7), ranToday: false)
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

#Preview("지난 러닝 · 큰", as: .systemLarge) {
    RunLastWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

#Preview("누적 · 큰", as: .systemLarge) {
    RunStatsWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

#Preview("RunView · 중간", as: .systemMedium) {
    RunDashboardWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}

#Preview("RunView · 특대형", as: .systemExtraLarge) {
    RunDashboardWidget()
} timeline: {
    SampleData.entry(at: SampleData.date(hour: 9), ranToday: true)
}
