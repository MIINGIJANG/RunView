import Foundation
import BackgroundTasks
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published var runs: [RunRecord] = SharedStore.loadRuns()
    @Published var weather: WeatherSnapshot? = SharedStore.loadWeather()
    @Published var lastSync: Date? = SharedStore.runsUpdatedAt
    @Published var message: String?
    @Published var isRefreshing = false
    @Published var usingDefaultLocation = !SharedStore.hasSavedCoordinate
    @Published var morningHour: Int = SharedStore.morningHour {
        didSet {
            SharedStore.morningHour = morningHour
            Task { await refreshWeather(force: true) }
        }
    }

    private let location = LocationProvider()

    var summary: RunSummary { RunSummary.make(runs: runs, at: .now) }

    /// 앱이 화면에 나올 때마다 호출 (= 폰 잠금 해제 후 앱을 열면 거리 갱신)
    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        message = nil
        await refreshRuns()
        await refreshWeather(force: false)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func refreshRuns() async {
        guard HealthSync.shared.isAvailable else {
            message = "이 기기에서는 건강 데이터를 쓸 수 없어요."
            return
        }
        do {
            try await HealthSync.shared.requestAuthorization()
            runs = try await HealthSync.shared.sync()
            lastSync = SharedStore.runsUpdatedAt
            if runs.isEmpty {
                message = "이번 달 러닝 기록이 없거나, 건강 앱에서 '운동' 읽기 권한이 꺼져 있어요."
            }
        } catch {
            message = "건강 데이터 동기화 실패: \(error.localizedDescription)"
        }
    }

    func refreshWeather(force: Bool) async {
        if let cached = SharedStore.loadWeather(), !force,
           Date.now.timeIntervalSince(cached.fetchedAt) < 1800 {
            weather = cached
            return
        }
        if let loc = await location.requestLocation() {
            SharedStore.saveCoordinate(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
        }
        usingDefaultLocation = !SharedStore.hasSavedCoordinate
        let coord = SharedStore.coordinate
        do {
            let fresh = try await WeatherClient.fetch(latitude: coord.latitude, longitude: coord.longitude,
                                                      morningHour: morningHour)
            SharedStore.saveWeather(fresh)
            weather = fresh
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            message = "날씨를 못 받았어요: \(error.localizedDescription)"
        }
    }
}

/// 백그라운드 새로고침 (iOS가 적당한 때 실행, 보장되지는 않음)
enum BackgroundRefresh {
    static var identifier: String { (Bundle.main.bundleIdentifier ?? "runstandby") + ".refresh" }

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            handle(task)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date.now.addingTimeInterval(60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task {
            // 잠금 상태면 HealthKit 읽기는 실패할 수 있어요 → 그냥 넘어감
            _ = try? await HealthSync.shared.sync()
            let coord = SharedStore.coordinate
            if let w = try? await WeatherClient.fetch(latitude: coord.latitude, longitude: coord.longitude) {
                SharedStore.saveWeather(w)
            }
            WidgetCenter.shared.reloadAllTimelines()
            task.setTaskCompleted(success: !Task.isCancelled)
        }
        task.expirationHandler = { work.cancel() }
    }
}
