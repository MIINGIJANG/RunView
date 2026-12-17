import Foundation

/// Open-Meteo 예보 API (비상업 무료, API 키 불필요).
/// 문서: https://open-meteo.com/en/docs  ·  데이터 라이선스: CC BY 4.0 (앱에 출처 표기)
enum WeatherClient {
    struct Response: Decodable {
        let utc_offset_seconds: Int
        let hourly: Hourly

        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]
            let apparent_temperature: [Double?]
            let wind_speed_10m: [Double?]
            let precipitation_probability: [Double?]
            let weather_code: [Double?]
        }
    }

    enum WeatherError: Error { case badURL, badStatus(Int), noMorningData }

    static func fetch(latitude: Double,
                      longitude: Double,
                      morningHour: Int = SharedStore.morningHour) async throws -> WeatherSnapshot {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            .init(name: "latitude", value: String(format: "%.4f", latitude)),
            .init(name: "longitude", value: String(format: "%.4f", longitude)),
            .init(name: "hourly", value: "temperature_2m,apparent_temperature,wind_speed_10m,precipitation_probability,weather_code"),
            .init(name: "wind_speed_unit", value: "ms"),
            .init(name: "timezone", value: "auto"),
            .init(name: "forecast_days", value: "3"),
        ]
        guard let url = comps?.url else { throw WeatherError.badURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw WeatherError.badStatus(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        let mornings = parseMornings(decoded, morningHour: morningHour)
        guard !mornings.isEmpty else { throw WeatherError.noMorningData }
        return WeatherSnapshot(fetchedAt: .now, mornings: mornings)
    }

    /// 하루마다 "아침 시각"의 기온·체감·바람을 고르고,
    /// 비 확률은 러닝 시간대(아침 -1시간 ~ +2시간) 중 최댓값을 써요.
    static func parseMornings(_ r: Response, morningHour: Int) -> [MorningWeather] {
        let tz = TimeZone(secondsFromGMT: r.utc_offset_seconds) ?? .current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = tz
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        let h = r.hourly
        let dates = h.time.map { formatter.date(from: $0) }
        var result: [MorningWeather] = []

        for (i, date) in dates.enumerated() {
            guard let date, cal.component(.hour, from: date) == morningHour,
                  let t = value(h.temperature_2m, i),
                  let feels = value(h.apparent_temperature, i) else { continue }

            let window = max(0, i - 1)...min(dates.count - 1, i + 2)
            let rain = window.compactMap { value(h.precipitation_probability, $0) }.max() ?? 0

            result.append(MorningWeather(
                time: date,
                temperature: t,
                apparentTemperature: feels,
                windSpeed: value(h.wind_speed_10m, i) ?? 0,
                precipitationProbability: Int(rain.rounded()),
                weatherCode: Int(value(h.weather_code, i) ?? 3)
            ))
        }
        return result
    }

    private static func value(_ array: [Double?], _ i: Int) -> Double? {
        i < array.count ? array[i] : nil
    }
}
