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
        // (며칠 전, km, 분, 평균 심박)
        var specs: [(Int, Double, Double, Double)] = [
            (1, 8.2, 46, 152), (3, 5.0, 27, 148), (5, 12.4, 70, 155),
            (8, 6.1, 34, 150), (10, 10.0, 56, 154), (13, 5.3, 29, 147),
        ]
        if ranToday { specs.append((0, 7.4, 39.6, 156)) }

        return specs.compactMap { daysAgo, km, minutes, hr in
            guard let day = cal.date(byAdding: .day, value: -daysAgo, to: today),
                  let start = cal.date(bySettingHour: 6, minute: 30, second: 0, of: day) else { return nil }
            let end = start.addingTimeInterval(minutes * 60)
            return RunRecord(id: UUID(), start: start, end: end, distanceMeters: km * 1000,
                             duration: minutes * 60, avgHeartRate: hr, energyKcal: km * 68)
        }
    }

    static func weather(reference: Date = .now) -> WeatherSnapshot {
        let cal = Calendar.runCalendar
        let mornings: [MorningWeather] = (0..<3).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: offset, to: reference),
                  let t = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day) else { return nil }
            let temps: [(Double, Double, Double, Int, Int)] = [(-2, -6, 3.1, 10, 1), (1, -3, 4.2, 30, 3), (3, 0, 2.0, 60, 61)]
            let v = temps[offset]
            return MorningWeather(time: t, temperature: v.0, apparentTemperature: v.1,
                                  windSpeed: v.2, precipitationProbability: v.3, weatherCode: v.4)
        }
        return WeatherSnapshot(fetchedAt: reference, mornings: mornings)
    }
}
