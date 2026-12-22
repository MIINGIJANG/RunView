import Foundation

// MARK: - 러닝 기록 (HealthKit 운동 기록 하나)

struct RunRecord: Codable, Hashable, Identifiable {
    let id: UUID
    let start: Date
    let end: Date
    let distanceMeters: Double
    let duration: TimeInterval        // 초

    var distanceKm: Double { distanceMeters / 1000 }
}

// MARK: - 위젯에 보여줄 요약

struct RunSummary: Hashable {
    let monthKm: Double
    let monthCount: Int
    let weekKm: Double
    let weekCount: Int
    /// 오늘 달린 기록 합계 (없으면 nil)
    let today: TodayRun?
    /// 가장 최근에 끝난 러닝 하나 (오른쪽 "지난 러닝" 위젯)
    var lastRun: RunRecord? = nil
    /// 이번 달 뛴 날 → 그날 거리 합계(km). 누적 위젯의 달력에 점으로 찍어요.
    var monthRunDays: [Int: Double] = [:]

    struct TodayRun: Hashable {
        let count: Int                // 오늘 몇 번 뛰었는지 (여러 번이면 합계)
        let distanceKm: Double
        let duration: TimeInterval
        let lastEnd: Date
        /// 오늘 기록들의 id, 끝난 시각 순 (경로 찾을 때 사용)
        var runIDs: [UUID] = []

        /// 초/km
        var paceSecondsPerKm: Double? {
            distanceKm > 0.05 ? duration / distanceKm : nil
        }
    }

    static func make(runs: [RunRecord], at date: Date, calendar: Calendar = .runCalendar) -> RunSummary {
        let monthStart = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let dayStart = calendar.startOfDay(for: date)

        // 한 번만 훑으며 이번 달·이번 주·오늘 합계와 가장 최근 기록을 같이 구해요
        // (아직 끝나지 않은 미래 기록, 같은 기록 중복은 제외. 날짜 구분은 "끝난 시각" 기준)
        var seen = Set<UUID>(minimumCapacity: runs.count)
        var monthKm = 0.0, monthCount = 0, weekKm = 0.0, weekCount = 0
        var todayKm = 0.0, todayDuration: TimeInterval = 0
        var todayRuns: [RunRecord] = []
        var lastRun: RunRecord?
        var monthRunDays: [Int: Double] = [:]
        for run in runs where run.end <= date && seen.insert(run.id).inserted {
            if lastRun == nil || run.end > lastRun!.end { lastRun = run }
            if run.end >= monthStart {
                monthKm += run.distanceKm
                monthCount += 1
                monthRunDays[calendar.component(.day, from: run.end), default: 0] += run.distanceKm
            }
            if run.end >= weekStart { weekKm += run.distanceKm; weekCount += 1 }
            if run.end >= dayStart {
                todayKm += run.distanceKm
                todayDuration += run.duration
                todayRuns.append(run)
            }
        }

        var todayRun: TodayRun? = nil
        if !todayRuns.isEmpty {
            todayRuns.sort { $0.end < $1.end }
            todayRun = TodayRun(
                count: todayRuns.count,
                distanceKm: todayKm,
                duration: todayDuration,
                lastEnd: todayRuns[todayRuns.count - 1].end,
                runIDs: todayRuns.map(\.id)
            )
        }

        return RunSummary(
            monthKm: monthKm,
            monthCount: monthCount,
            weekKm: weekKm,
            weekCount: weekCount,
            today: todayRun,
            lastRun: lastRun,
            monthRunDays: monthRunDays
        )
    }
}

// MARK: - 공용 달력 (월요일 시작, 한국어)

extension Calendar {
    /// 한 번만 만들어 두고 같이 써요 (화면을 그릴 때마다 새로 만들지 않게). 시간대는 기기 설정을 따라 자동으로 바뀌어요
    static let runCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "ko_KR")
        cal.timeZone = .autoupdatingCurrent
        cal.firstWeekday = 2 // 월요일
        cal.minimumDaysInFirstWeek = 4
        return cal
    }()
}

// MARK: - 표시용 포맷

enum Format {
    /// 거리는 소수점 두 자리까지 (예: 42.98)
    static func km(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// 지난 러닝 위젯의 시간: "0h 40m" (분은 반올림, 두 자리)
    static func hoursMinutes(_ seconds: TimeInterval) -> String {
        let total = Int((max(seconds, 0) / 60).rounded())
        return String(format: "%dh %02dm", total / 60, total % 60)
    }

    static func pace(_ secondsPerKm: Double?) -> String {
        guard let p = secondsPerKm, p.isFinite else { return "--" }
        let s = Int(p.rounded())
        return String(format: "%dm %02ds", s / 60, s % 60)   // 예: 5m 21s
    }

    /// 지난 러닝 날짜: "오늘", "어제", 그 전은 "12월 19일"
    static func runDay(_ end: Date, now: Date, calendar: Calendar = .runCalendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: end),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        // 오늘이 아니면 "12월 20일"처럼 날짜로
        if days < 1 { return "오늘" }
        let c = calendar.dateComponents([.month, .day], from: end)
        return "\(c.month ?? 0)월 \(c.day ?? 0)일"
    }
}
