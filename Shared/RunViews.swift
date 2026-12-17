import SwiftUI
import WidgetKit

// MARK: - 색

struct RunPalette {
    let primary: Color
    let secondary: Color
    let tertiary: Color
    let accent: Color
    let background: Color

    static let day = RunPalette(
        primary: .white,
        secondary: .white.opacity(0.62),
        tertiary: .white.opacity(0.38),
        accent: Color(red: 0.22, green: 0.90, blue: 0.48),
        background: Color(red: 0.06, green: 0.06, blue: 0.07)
    )

    /// 앱 미리보기에서 "시스템 야간 모드"가 어떻게 보이는지 흉내 내는 용도
    static let night = RunPalette(
        primary: Color(red: 1.00, green: 0.23, blue: 0.19),
        secondary: Color(red: 1.00, green: 0.23, blue: 0.19).opacity(0.62),
        tertiary: Color(red: 1.00, green: 0.23, blue: 0.19).opacity(0.38),
        accent: Color(red: 1.00, green: 0.23, blue: 0.19),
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

    static func make(_ mode: WidgetRenderingMode) -> RunPalette {
        mode == .fullColor ? .day : .vibrant
    }
}

// MARK: - 왼쪽: 거리 (러닝 전 = 누적, 러닝 후 = 오늘 기록)

struct StatsView: View {
    let summary: RunSummary
    let date: Date
    let palette: RunPalette
    /// 앱이 한 번도 동기화하지 않았으면 nil
    var lastSync: Date? = .distantPast

    var body: some View {
        if lastSync == nil {
            noDataView
        } else if let today = summary.today {
            todayView(today)
        } else {
            cumulativeView
        }
    }

    /// 마지막 동기화가 하루보다 오래됐으면 작게 알려줘요
    private var isStale: Bool {
        guard let lastSync, lastSync != .distantPast else { return false }
        return date.timeIntervalSince(lastSync) > 24 * 3600
    }

    private var noDataView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("러닝 거리", systemImage: "figure.run")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.secondary)
            Text("앱을 한 번 열어\n건강 데이터를 연결해 주세요.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.primary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var monthTitle: String {
        "\(Calendar.runCalendar.component(.month, from: date))월 누적"
    }

    private var cumulativeView: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(monthTitle, systemImage: "figure.run")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.secondary)

            BigNumber(value: Format.km(summary.monthKm), unit: "km", palette: palette)

            Spacer(minLength: 0)

            Row(title: "이번 주", value: "\(Format.km(summary.weekKm)) km", palette: palette)
            Text(isStale ? "앱을 열면 최신 기록으로 바뀌어요" : "이번 달 \(summary.monthCount)회 · 이번 주 \(summary.weekCount)회")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.tertiary)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func todayView(_ today: RunSummary.TodayRun) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(today.count > 1 ? "오늘 러닝 \(today.count)회" : "오늘 러닝 완료", systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accent)
                .widgetAccentable()

            BigNumber(value: Format.km(today.distanceKm), unit: "km", palette: palette)

            Spacer(minLength: 0)

            Row(title: "시간", value: Format.duration(today.duration), palette: palette)
            Row(title: "페이스", value: "\(Format.pace(today.paceSecondsPerKm))/km", palette: palette)
            if let hr = today.avgHeartRate {
                Row(title: "평균 심박", value: "\(Int(hr.rounded()))", palette: palette)
            } else {
                Row(title: "이번 달", value: "\(Format.km(summary.monthKm)) km", palette: palette)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - 오른쪽: 아침 날씨

struct WeatherView: View {
    let weather: WeatherSnapshot?
    let date: Date
    let ranToday: Bool
    let palette: RunPalette

    var body: some View {
        let pick = WeatherPick.choose(weather, at: date, ranToday: ranToday)

        if let item = pick.main {
            let main = item.weather
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(item.title)
                    Spacer(minLength: 0)
                    Image(systemName: WeatherCodeInfo.symbol(main.weatherCode))
                        .symbolRenderingMode(.monochrome)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Format.temp(main.temperature))
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.primary)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text("체감 \(Format.temp(main.apparentTemperature))")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Label(Format.wind(main.windSpeed), systemImage: "wind")
                    Label("\(main.precipitationProbability)%", systemImage: "umbrella.fill")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.primary)
                .labelStyle(TightLabelStyle())

                if let other = pick.other {
                    Text("\(other.shortTitle) \(Format.temp(other.weather.temperature)) · 비 \(other.weather.precipitationProbability)%")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.tertiary)
                        .padding(.top, 3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label("날씨", systemImage: "cloud.sun")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.secondary)
                Text("날씨 정보가 없어요.\n인터넷 연결 후 앱을 열어 주세요.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.primary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - 작은 부품

struct BigNumber: View {
    let value: String
    let unit: String
    let palette: RunPalette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 54, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.primary)
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(unit)
                .font(.system(size: 18, weight: .bold, design: .rounded))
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
        .font(.system(size: 15, weight: .semibold))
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
