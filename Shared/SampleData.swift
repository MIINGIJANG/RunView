import Foundation

/// Xcode 미리보기·위젯 갤러리용 더미 데이터
enum SampleData {
    static func date(hour: Int, minute: Int = 0) -> Date {
        let cal = Calendar.runCalendar
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    static func runs(ranToday: Bool, reference: Date = .now) -> [RunRecord] {
        let cal = Calendar.runCalendar
        let today = cal.startOfDay(for: reference)
        // (며칠 전, km, 분)
        var specs: [(Int, Double, Double)] = [
            (1, 8.2, 46), (3, 5.0, 27), (5, 12.4, 70),
            (8, 6.1, 34), (10, 10.0, 56), (13, 5.3, 29),
        ]
        if ranToday { specs.append((0, 7.4, 39.6)) }

        return specs.compactMap { daysAgo, km, minutes in
            guard let day = cal.date(byAdding: .day, value: -daysAgo, to: today),
                  let start = cal.date(bySettingHour: 6, minute: 30, second: 0, of: day) else { return nil }
            let end = start.addingTimeInterval(minutes * 60)
            let id = daysAgo == 0 ? todayRunID : (daysAgo == 1 ? yesterdayRunID : UUID())
            return RunRecord(id: id, start: start, end: end, distanceMeters: km * 1000,
                             duration: minutes * 60)
        }
    }

    /// 오늘·어제 더미 러닝의 고정 id (경로와 연결)
    static let todayRunID = UUID(uuidString: "7A000000-0000-4000-8000-000000007400")!
    static let yesterdayRunID = UUID(uuidString: "7A000000-0000-4000-8000-000000008200")!

    /// 오늘(7.4km)·어제(8.2km) 더미 경로. 어제 코스는 오늘 코스를 좌우로 뒤집고 거리만큼 키운 모양이에요.
    static func routes(reference: Date = .now) -> [RunRoute] {
        let cal = Calendar.runCalendar
        let yesterday = cal.date(byAdding: .day, value: -1, to: reference) ?? reference
        let yStart = cal.date(bySettingHour: 6, minute: 30, second: 0, of: yesterday) ?? yesterday
        let k = Float(8.2 / 7.4)
        let mirrored = routeMeters.map { RoutePoint(x: -Float($0.0) * k, y: Float($0.1) * k) }
        return [route(reference: reference),
                RunRoute(runID: yesterdayRunID, end: yStart.addingTimeInterval(46 * 60), points: mirrored)]
    }

    /// 오늘 더미 러닝 경로: 길을 따라 꺾어 돌아오는 7.4km 코스 (출발점 기준 미터)
    static func route(reference: Date = .now) -> RunRoute {
        let cal = Calendar.runCalendar
        let start = cal.date(bySettingHour: 6, minute: 30, second: 0, of: reference) ?? reference
        return RunRoute(runID: todayRunID, end: start.addingTimeInterval(39.6 * 60),
                        points: routeMeters.map { RoutePoint(x: Float($0.0), y: Float($0.1)) })
    }

    static let routeMeters: [(Int, Int)] = [
        // 도로를 따라 꺾어 도는 코스 (스트라바 지도처럼 각진 선)
        (0, 0), (0, 493), (-334, 493), (-334, 722), (-669, 722), (-950, 1003), (-1496, 1003), (-1496, 616), (-2024, 616), (-2024, 106), (-1804, -158), (-1804, -563), (-1232, -563), (-1232, -334), (-722, -334), (-722, -669), (-229, -669), (-229, -264), (0, 0),
    ]
}
