import Foundation

// MARK: - 러닝 기록 (HealthKit 운동 기록 하나)

struct RunRecord: Codable, Hashable, Identifiable {
    let id: UUID
    let start: Date
    let end: Date
    let distanceMeters: Double
    let duration: TimeInterval        // 초
    let avgHeartRate: Double?         // bpm
    let energyKcal: Double?

    var distanceKm: Double { distanceMeters / 1000 }
}

// MARK: - 아침 날씨 (하루에 한 개)

struct MorningWeather: Codable, Hashable {
    /// 그날 아침 기준 시각 (예: 07:00)
    let time: Date
    let temperature: Double           // °C
    let apparentTemperature: Double   // 체감온도 °C
    let windSpeed: Double             // m/s
    let precipitationProbability: Int // %
    let weatherCode: Int              // WMO 코드
}

struct WeatherSnapshot: Codable, Hashable {
    let fetchedAt: Date
    let mornings: [MorningWeather]    // 오늘·내일·모레 아침

    func morning(on day: Date, calendar: Calendar = .runCalendar) -> MorningWeather? {
        mornings.first { calendar.isDate($0.time, inSameDayAs: day) }
    }
}

// MARK: - 위젯에 보여줄 요약

struct RunSummary: Hashable {
    let monthKm: Double
    let monthCount: Int
    let weekKm: Double
    let weekCount: Int
    /// 오늘 달린 기록 합계 (없으면 nil → "러닝 전" 모드)
    let today: TodayRun?

    struct TodayRun: Hashable {
        let count: Int                // 오늘 몇 번 뛰었는지 (여러 번이면 합계)
        let distanceKm: Double
        let duration: TimeInterval
        let avgHeartRate: Double?
        let energyKcal: Double?
        let lastEnd: Date

        /// 초/km
        var paceSecondsPerKm: Double? {
            distanceKm > 0.05 ? duration / distanceKm : nil
        }
    }

    static func make(runs: [RunRecord], at date: Date, calendar: Calendar = .runCalendar) -> RunSummary {
        let monthStart = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let dayStart = calendar.startOfDay(for: date)

        // 아직 끝나지 않은(미래) 기록, 같은 기록 중복은 제외
        var seen = Set<UUID>()
        let past = runs.filter { $0.end <= date && seen.insert($0.id).inserted }
        // 날짜 구분은 "끝난 시각" 기준 (자정 직전에 시작해 자정 넘어 끝나면 새 날 기록)
        let month = past.filter { $0.end >= monthStart }
        let week = past.filter { $0.end >= weekStart }
        let today = past.filter { $0.end >= dayStart }

        var todayRun: TodayRun? = nil
        if !today.isEmpty {
            let hrs = today.compactMap(\.avgHeartRate)
            let kcals = today.compactMap(\.energyKcal)
            todayRun = TodayRun(
                count: today.count,
                distanceKm: today.reduce(0) { $0 + $1.distanceKm },
                duration: today.reduce(0) { $0 + $1.duration },
                avgHeartRate: hrs.isEmpty ? nil : hrs.reduce(0, +) / Double(hrs.count),
                energyKcal: kcals.isEmpty ? nil : kcals.reduce(0, +),
                lastEnd: today.map(\.end).max() ?? date
            )
        }

        return RunSummary(
            monthKm: month.reduce(0) { $0 + $1.distanceKm },
            monthCount: month.count,
            weekKm: week.reduce(0) { $0 + $1.distanceKm },
            weekCount: week.count,
            today: todayRun
        )
    }
}

// MARK: - 날씨 위젯에서 무엇을 크게 보여줄지

enum WeatherPick {
    struct Item: Hashable {
        let title: String          // "오늘 아침 7시" / "내일 아침 7시"
        let shortTitle: String     // "오늘 아침" / "내일 아침"
        let weather: MorningWeather
    }

    /// 아침 10시 전이고 아직 안 뛰었으면 오늘 아침 우선, 그 외(10시 이후·러닝 후)는 내일 아침 우선.
    /// 우선할 날 데이터가 없으면 다른 날로 대신 보여줘요.
    static func prefersTomorrow(at date: Date, ranToday: Bool, calendar: Calendar = .runCalendar) -> Bool {
        ranToday || calendar.component(.hour, from: date) >= 10
    }

    static func choose(_ snapshot: WeatherSnapshot?, at date: Date, ranToday: Bool,
                       calendar: Calendar = .runCalendar) -> (main: Item?, other: Item?) {
        guard let snapshot else { return (nil, nil) }
        let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date

        func item(_ day: Date, _ label: String) -> Item? {
            guard let w = snapshot.morning(on: day, calendar: calendar) else { return nil }
            let hour = calendar.component(.hour, from: w.time)
            return Item(title: "\(label) \(hour)시", shortTitle: label, weather: w)
        }
        let today = item(date, "오늘 아침")
        let tomorrow = item(tomorrowDate, "내일 아침")

        let first = prefersTomorrow(at: date, ranToday: ranToday) ? tomorrow : today
        let second = prefersTomorrow(at: date, ranToday: ranToday) ? today : tomorrow
        return first != nil ? (first, second) : (second, nil)
    }
}

// MARK: - 공용 달력 (월요일 시작, 한국어)

extension Calendar {
    static var runCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "ko_KR")
        cal.timeZone = .current
        cal.firstWeekday = 2 // 월요일
        cal.minimumDaysInFirstWeek = 4
        return cal
    }
}

// MARK: - 표시용 포맷

enum Format {
    static func km(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f", value) : String(format: "%.1f", value)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func pace(_ secondsPerKm: Double?) -> String {
        guard let p = secondsPerKm, p.isFinite else { return "--" }
        let s = Int(p.rounded())
        return String(format: "%d'%02d\"", s / 60, s % 60)
    }

    static func temp(_ value: Double) -> String {
        "\(Int(value.rounded()))°"
    }

    static func wind(_ value: Double) -> String {
        String(format: "%.0fm/s", value)
    }
}

// MARK: - WMO 날씨 코드 → 아이콘/이름

enum WeatherCodeInfo {
    static func symbol(_ code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 80...82: return "cloud.heavyrain.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func name(_ code: Int) -> String {
        switch code {
        case 0: return "맑음"
        case 1, 2: return "구름 조금"
        case 3: return "흐림"
        case 45, 48: return "안개"
        case 51...57: return "이슬비"
        case 61...67: return "비"
        case 71...77: return "눈"
        case 80...82: return "소나기"
        case 85, 86: return "눈 소나기"
        case 95...99: return "뇌우"
        default: return "-"
        }
    }
}
