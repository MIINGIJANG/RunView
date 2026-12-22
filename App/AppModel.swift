import Foundation
import BackgroundTasks
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published var runs: [RunRecord] = SharedStore.loadRuns() {
        didSet { summary = RunSummary.make(runs: runs, at: .now) }
    }
    @Published var routes: [RunRoute] = SharedStore.loadRoutes()
    @Published var lastSync: Date? = SharedStore.runsUpdatedAt
    @Published var message: String?
    @Published var isRefreshing = false
    /// 화면이 그려질 때마다 다시 계산하지 않고, 기록이 바뀔 때(동기화)만 한 번 계산해 둬요
    @Published private(set) var summary = RunSummary.make(runs: SharedStore.loadRuns(), at: .now)

    /// 앱이 화면에 나올 때마다 호출 (= 폰 잠금 해제 후 앱을 열면 거리 갱신)
    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        message = nil
        await refreshRuns()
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
            routes = SharedStore.loadRoutes()
            lastSync = SharedStore.runsUpdatedAt
            if runs.isEmpty {
                message = "이번 달 러닝 기록이 없거나, 건강 앱에서 '운동' 읽기 권한이 꺼져 있어요."
            }
        } catch {
            message = "건강 데이터 동기화 실패: \(error.localizedDescription)"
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
            WidgetCenter.shared.reloadAllTimelines()
            task.setTaskCompleted(success: !Task.isCancelled)
        }
        task.expirationHandler = { work.cancel() }
    }
}
