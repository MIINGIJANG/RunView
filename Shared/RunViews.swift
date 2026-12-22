import SwiftUI
import WidgetKit

// MARK: - 색

struct RunPalette {
    let primary: Color
    let secondary: Color
    let tertiary: Color
    let accent: Color
    let background: Color
    /// 밝은 바탕(라이트 모드). 경로 그라데이션의 흐린 시작을 검정 대신 흰색 쪽으로 섞어요
    var isLight: Bool = false

    static let day = RunPalette(
        primary: .white,
        secondary: .white.opacity(0.62),
        tertiary: .white.opacity(0.38),
        accent: Color(red: 0.878, green: 0.631, blue: 0.0),   // 시그니처: 진한 호박색 #E0A100 (라이트·다크 같은 색)
        background: Color(red: 0.06, green: 0.06, blue: 0.07)
    )

    /// 홈 화면 라이트 모드: 흰 바탕, 검은 글씨. 시그니처 진한 호박색(#E0A100) 그대로
    static let light = RunPalette(
        primary: Color(red: 0.07, green: 0.07, blue: 0.08),
        secondary: Color.black.opacity(0.55),
        tertiary: Color.black.opacity(0.28),
        accent: Color(red: 0.878, green: 0.631, blue: 0.0),
        background: .white,
        isLight: true
    )

    /// 앱 미리보기에서 "시스템 야간 모드"가 어떻게 보이는지 흉내 내는 용도
    static let night = RunPalette(
        // 대비를 올린 빨강 #FF5A4F, 보조 글씨도 더 진하게 (0.62 → 0.86, 0.38 → 0.6)
        primary: Color(red: 1.00, green: 0.35, blue: 0.31),
        secondary: Color(red: 1.00, green: 0.35, blue: 0.31).opacity(0.86),
        tertiary: Color(red: 1.00, green: 0.35, blue: 0.31).opacity(0.6),
        accent: Color(red: 1.00, green: 0.35, blue: 0.31),
        background: .black
    )

    /// 밤의 빨간 톤은 시간으로 정하지 않고 시스템에 맡겨요.
    /// 스탠바이는 어두운 곳에서 위젯을 vibrant 모드로 바꿔 빨간 단색으로 칠해요.
    /// vibrant/accented 모드에서는 흰색 밝기 차이만 남기면 시스템이 읽기 좋게 색을 입혀요.
    static let vibrant = RunPalette(
        primary: .white,
        secondary: .white.opacity(0.65),
        tertiary: .white.opacity(0.45),
        accent: .white,
        background: .clear
    )

    /// 누적·지난 러닝 위젯의 안쪽 여백 (시스템 기본 여백을 끄고 이 값만 써요)
    static let widgetPadding: CGFloat = 10

    /// 풀 컬러면 시스템 라이트·다크 설정을 따라요. 스탠바이는 늘 어두운 화면이라 다크(.day)로 나와요
    static func make(_ mode: WidgetRenderingMode, _ scheme: ColorScheme = .dark) -> RunPalette {
        guard mode == .fullColor else { return .vibrant }
        return scheme == .light ? .light : .day
    }
}

// MARK: - 크기 배율 (홈 화면 큰 위젯용)

/// 작은 위젯(스탠바이)을 1로 두고, 큰 위젯에선 글꼴·칸·선 굵기를 이 배율만큼 같이 키워요.
/// 그래서 어느 크기에서도 비율과 모양이 작은 위젯과 똑같아요
private struct RunScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
/// 중간 위젯처럼 두 내용을 한 위젯에 넣을 땐 각자의 RunView 로고를 끄고 위젯 가운데 아래에 하나만 둬요
private struct RunShowsBrandKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var runShowsBrand: Bool {
        get { self[RunShowsBrandKey.self] }
        set { self[RunShowsBrandKey.self] = newValue }
    }
    var runScale: CGFloat {
        get { self[RunScaleKey.self] }
        set { self[RunScaleKey.self] = newValue }
    }
}

// MARK: - 누적 (러닝 전·후 구분 없이 늘 이번 달·이번 주)

struct StatsView: View {
    let summary: RunSummary
    let date: Date
    let palette: RunPalette
    /// 앱이 한 번도 동기화하지 않았으면 nil
    var lastSync: Date? = .distantPast
    @Environment(\.runScale) private var scale

    var body: some View {
        // 기록이 없거나 건강 권한이 없어도 안내 문구 대신 0km와 빈 달력을 그대로 보여줘요
        cumulativeView
    }

    /// 마지막 동기화가 하루보다 오래됐으면 작게 알려줘요
    private var isStale: Bool {
        guard let lastSync, lastSync != .distantPast else { return false }
        return date.timeIntervalSince(lastSync) > 24 * 3600
    }

    /// "12월"과 "km"는 같은 글꼴, 같은 간격(달력 위 / 숫자 아래)으로 맞춰요
    static let smallLabelFont = labelFont(1)
    static func labelFont(_ scale: CGFloat) -> Font { .system(size: 8 * scale, weight: .bold).width(.expanded) }   // RunView 로고와 같은 크기·굵기·폭
    static let labelGap: CGFloat = 4

    private var monthTitle: String {
        "\(Calendar.runCalendar.component(.month, from: date))월"
    }

    /// "49.10"과 달력은 위젯 전체의 세로 정중앙에 와요.
    /// 오른쪽은 "12월"과 달력을 한 묶음으로 세로 가운데에 둬요.
    /// "km"도 숫자 아래에 겹쳐 붙여서, 숫자 자체가 정중앙에 오도록 해요.
    private var cumulativeView: some View {
        // 위: 이번 달 거리, 아래: 이번 달 점 달력. "12월"은 위 가운데, 로고는 아래에 겹쳐 올려요
        VStack(spacing: 6 * scale) {
            // 오른쪽 위젯처럼 km도 숫자와 같은 글꼴
            Text("\(Format.km(summary.monthKm))km")   // 오른쪽 위젯 숫자(StatLine)와 같은 글꼴
                .font(.system(size: 13 * scale, weight: .bold).width(.expanded))
                .monospacedDigit()
                .foregroundStyle(palette.primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            // 기록이 하루 넘게 오래됐을 때만 안내
            if isStale {
                Text("앱 열어 갱신")
                    .font(.system(size: 10 * scale, weight: .medium).width(.expanded))
                    .foregroundStyle(palette.tertiary)
            }

            MonthDots(date: date, runDays: summary.monthRunDays, palette: palette,
                      cell: MonthDots.defaultCell * scale, dotSize: 10 * scale)
                .frame(width: MonthDots.defaultCell * scale * 7)
        }
        .modifier(WidgetFrame(label: monthTitle, palette: palette))
    }
}

// MARK: - 지난 러닝 세 묶음 (경로 있을 때·없을 때 같은 모양)

/// 거리·페이스·시간. 공통 칸 높이(= 왼쪽 누적 숫자 위 ~ 달력 아래)를 꽉 채워요
struct StatColumn: View {
    let run: RunRecord
    let pace: Double?
    let palette: RunPalette

    var body: some View {
        VStack(spacing: 0) {
            StatLine(title: "거리", value: "\(Format.km(run.distanceKm))km", palette: palette)
            Spacer(minLength: 0)
            StatLine(title: "페이스", value: Format.pace(pace), palette: palette)
            Spacer(minLength: 0)
            StatLine(title: "시간", value: Format.hoursMinutes(run.duration), palette: palette)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - 지난 러닝 숫자 (작은 제목 + 같은 글꼴의 값)

struct StatLine: View {
    let title: String
    let value: String
    let palette: RunPalette
    @Environment(\.runScale) private var scale

    var body: some View {
        VStack(spacing: 2 * scale) {
            Text(title)
                .font(.system(size: 8 * scale, weight: .semibold).width(.expanded))
                .foregroundStyle(palette.secondary)
            Text(value)
                .font(.system(size: 13 * scale, weight: .bold).width(.expanded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(palette.primary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

// MARK: - 두 위젯 공통 틀: 오른쪽 위 라벨("12월" / "8월 3일") + 아래 가운데 RunView

/// 두 위젯이 이 틀 하나를 같이 써서, 라벨과 로고의 글꼴·위치가 완전히 같아요.
/// 내용은 두 위젯 모두 같은 크기(content)의 칸 안에 놓고, 그 칸을 위젯 가운데에 둬요.
struct WidgetFrame: ViewModifier {
    /// 두 위젯의 내용(라벨·로고 제외)이 차지하는 영역. 둘이 같아서 크기 비율이 맞아요
    static let content = CGSize(width: 112, height: 100)
    let label: String
    let palette: RunPalette
    @Environment(\.runScale) private var scale
    @Environment(\.runShowsBrand) private var showsBrand

    func body(content: Content) -> some View {
        content
            .frame(width: Self.content.width * scale, height: Self.content.height * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .overlay(alignment: .top) {   // "12월"·"오늘" 라벨은 위 가운데
                Text(label)
                    .font(StatsView.labelFont(scale))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .overlay(alignment: .bottom) { if showsBrand { BrandMark(palette: palette) } }
    }
}

// MARK: - RunView 로고 (위젯 안 아래 가운데)

struct BrandMark: View {
    let palette: RunPalette
    @Environment(\.runScale) private var scale

    var body: some View {
        Text("RunView")
            .font(.system(size: 8 * scale, weight: .bold).width(.expanded))   // 10 → 8로 줄임
            .foregroundStyle(palette.secondary)
            .lineLimit(1)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

// MARK: - 이번 달 달력 (스트라바 Streak처럼 점만: 1일부터 7일씩 한 줄)
// 지난날 = 채운 점(뛴 날은 시그니처 색), 오늘 = 흰 테두리, 아직 안 온 날 = 빈 테두리 점

struct MonthDots: View {
    let date: Date
    let runDays: [Int: Double]
    let palette: RunPalette

    /// 한 칸 크기. 가로·세로가 같아서 점 사이 간격이 가로세로 같아요 (7칸 = 112 = 공통 내용 너비)
    var cell: CGFloat = MonthDots.defaultCell
    var dotSize: CGFloat = 10
    static let defaultCell: CGFloat = 16

    var body: some View {
        let cal = Calendar.runCalendar
        let days = cal.range(of: .day, in: .month, for: date) ?? 1..<31
        let today = cal.component(.day, from: date)
        // 요일에 맞춘 달력, 일요일 시작: 1일 앞은 그 요일만큼 빈칸 (weekday는 일요일 = 1)
        let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
        let lead = cal.component(.weekday, from: firstOfMonth) - 1
        let cells: [Int?] = Array(repeating: nil, count: lead) + days.map { Optional($0) }
        let rowCount = (cells.count + 6) / 7
        // 6줄인 달은 칸을 5/6로 줄여서 5줄인 달과 같은 높이에 들어가게 해요
        let k: CGFloat = rowCount > 5 ? 5.0 / 6.0 : 1
        let side = cell * k, size = dotSize * k

        VStack(spacing: 0) {
            ForEach(0..<rowCount, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        let i = r * 7 + c
                        dot(i < cells.count ? cells[i] : nil, today: today, size: size)
                            .frame(width: side, height: side)
                    }
                }
            }
        }
        .frame(width: cell * 7, height: cell * 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("이번 달 \(runDays.count)일 달림")
    }

    @ViewBuilder
    private func dot(_ day: Int?, today: Int, size dotSize: CGFloat) -> some View {
        if let day {
            let ran = runDays[day] != nil
            Group {
                if day > today {
                    // 아직 안 온 날: 빈 테두리
                    Circle().stroke(palette.tertiary.opacity(0.7), lineWidth: dotSize / 10)
                } else if day == today {
                    // 오늘: 흰 테두리 (오늘 뛰었으면 안을 시그니처 색으로)
                    ZStack {
                        if ran { Circle().fill(palette.accent).widgetAccentable() }
                        Circle().stroke(palette.primary, lineWidth: 1.3 * dotSize / 10)
                    }
                } else if ran {
                    // 지난날, 뛴 날
                    Circle().fill(palette.accent).widgetAccentable()
                } else {
                    // 지난날, 안 뛴 날: 회색으로 채움
                    Circle().fill(palette.tertiary.opacity(0.55))
                }
            }
            .frame(width: dotSize, height: dotSize)
        } else {
            Color.clear   // 1일 앞·마지막 줄 오른쪽 빈칸
        }
    }
}

// MARK: - 오른쪽: 지난 러닝 (가장 최근 기록 하나, 큰 경로 + 거리·시간·페이스)

struct LastRunView: View {
    let run: RunRecord?
    let route: RunRoute?
    let date: Date
    let palette: RunPalette
    var lastSync: Date? = .distantPast
    @Environment(\.runScale) private var scale

    var body: some View {
        // 기록이 없거나 건강 권한이 없으면(앱은 둘을 구분할 수 없어요) 0km, 0m 00s, 0h 00m과 별 다섯 개
        if let run, lastSync != nil {
            content(run)
        } else {
            emptyContent
        }
    }

    private var emptyContent: some View {
        HStack(spacing: 8 * scale) {
            VStack(spacing: 0) {
                StatLine(title: "거리", value: "\(Format.km(0))km", palette: palette)
                Spacer(minLength: 0)
                StatLine(title: "페이스", value: Format.pace(0), palette: palette)
                Spacer(minLength: 0)
                StatLine(title: "시간", value: Format.hoursMinutes(0), palette: palette)
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(maxHeight: .infinity)
            LoneStar(palette: palette, lineWidth: 3 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(WidgetFrame(label: "", palette: palette))
    }

    private func content(_ run: RunRecord) -> some View {
        let pace = run.distanceKm > 0.05 ? run.duration / run.distanceKm : nil
        // 가운데 정렬. 날짜는 누적 위젯의 "12월"처럼 오른쪽 위에 겹쳐 올려서 세로 자리를 아껴요
        return VStack(alignment: .center, spacing: 0) {
            if let route, route.points.count >= 2 {
                // 좌우 배치: 왼쪽에 거리·페이스·시간, 오른쪽에 경로
                HStack(spacing: 8 * scale) {
                    StatColumn(run: run, pace: pace, palette: palette)
                    LastRunRoute(route: route, palette: palette, lineWidth: 3 * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)   // 경로는 이 칸 안에서 비율 유지하며 정가운데
                }
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity)
            } else {
                // 경로가 없는 러닝(실내, 다른 앱 기록): 가짜 경로 대신 큰 별 하나
                HStack(spacing: 8 * scale) {
                    StatColumn(run: run, pace: pace, palette: palette)
                    LoneStar(palette: palette, lineWidth: 3 * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        }
        .modifier(WidgetFrame(label: Format.runDay(run.end, now: date), palette: palette))
    }
}

struct NoDataView: View {
    let title: String
    let message: String
    let palette: RunPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "figure.run")
                .font(.system(size: 13, weight: .semibold).width(.expanded))
                .foregroundStyle(palette.secondary)
            Text(message)
                .font(.system(size: 13, weight: .medium).width(.expanded))
                .foregroundStyle(palette.primary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - 작은 부품
// 글꼴: 스트라바 기록 화면처럼 넓은(Expanded) SF Pro. 한글은 시스템 한글 글꼴 그대로예요.

struct BigNumber: View {
    let value: String
    let unit: String
    let palette: RunPalette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 48, weight: .bold).width(.expanded))
                .monospacedDigit()
                .foregroundStyle(palette.primary)
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(unit)
                .font(.system(size: 17, weight: .semibold).width(.expanded))
                .foregroundStyle(palette.secondary)
        }
    }
}

struct Row: View {
    let title: String
    let value: String
    let palette: RunPalette

    var body: some View {
        HStack {
            Text(title).foregroundStyle(palette.secondary)
            Spacer(minLength: 4)
            Text(value).foregroundStyle(palette.primary).monospacedDigit()
        }
        .font(.system(size: 15, weight: .semibold).width(.expanded))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}
