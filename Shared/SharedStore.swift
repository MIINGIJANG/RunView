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
        static let routes = "routes.v1"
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

    // MARK: 경로 (최근 러닝 3개만, 기록당 최대 RouteMath.maxPoints개)

    static func saveRoutes(_ routes: [RunRoute]) {
        guard let data = try? encoder.encode(routes) else { return }
        defaults.set(data, forKey: Key.routes)
    }

    static func loadRoutes() -> [RunRoute] {
        guard let data = defaults.data(forKey: Key.routes),
              let routes = try? decoder.decode([RunRoute].self, from: data) else { return [] }
        return routes
    }
}
