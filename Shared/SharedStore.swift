import Foundation

/// 앱과 위젯이 같이 쓰는 저장소 (App Group UserDefaults).
/// App Group ID는 Info.plist의 "AppGroupID" 값(= Config.xcconfig의 APP_GROUP_ID)에서 읽어요.
enum SharedStore {
    static var appGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.example.runstandby"
    }

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    private enum Key {
        static let runs = "runs.v1"
        static let runsUpdatedAt = "runsUpdatedAt"
        static let weather = "weather.v1"
        static let latitude = "latitude"
        static let longitude = "longitude"
        static let morningHour = "morningHour"
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    // MARK: 러닝 기록

    static func saveRuns(_ runs: [RunRecord], updatedAt: Date = .now) {
        guard let data = try? encoder.encode(runs) else { return }
        defaults.set(data, forKey: Key.runs)
        defaults.set(updatedAt, forKey: Key.runsUpdatedAt)
    }

    static func loadRuns() -> [RunRecord] {
        guard let data = defaults.data(forKey: Key.runs),
              let runs = try? decoder.decode([RunRecord].self, from: data) else { return [] }
        return runs
    }

    static var runsUpdatedAt: Date? {
        defaults.object(forKey: Key.runsUpdatedAt) as? Date
    }

    // MARK: 날씨

    static func saveWeather(_ snapshot: WeatherSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: Key.weather)
    }

    static func loadWeather() -> WeatherSnapshot? {
        guard let data = defaults.data(forKey: Key.weather) else { return nil }
        return try? decoder.decode(WeatherSnapshot.self, from: data)
    }

    // MARK: 위치 (앱이 저장, 위젯이 날씨 받을 때 사용)

    static func saveCoordinate(latitude: Double, longitude: Double) {
        defaults.set(latitude, forKey: Key.latitude)
        defaults.set(longitude, forKey: Key.longitude)
    }

    /// 저장된 위치가 없으면 대구 중심 좌표를 기본값으로 써요.
    static var coordinate: (latitude: Double, longitude: Double) {
        if defaults.object(forKey: Key.latitude) != nil {
            return (defaults.double(forKey: Key.latitude), defaults.double(forKey: Key.longitude))
        }
        return (35.8714, 128.6014)
    }

    static var hasSavedCoordinate: Bool {
        defaults.object(forKey: Key.latitude) != nil
    }

    // MARK: 설정

    /// 보여줄 "아침" 시각 (기본 7시)
    static var morningHour: Int {
        get {
            let v = defaults.integer(forKey: Key.morningHour)
            return (4...11).contains(v) ? v : 7
        }
        set { defaults.set(newValue, forKey: Key.morningHour) }
    }
}
