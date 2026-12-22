import Foundation
import CoreLocation
import HealthKit
import WidgetKit

/// HealthKit에서 러닝 운동 기록을 읽어 App Group에 저장하는 담당.
/// 위젯은 잠금 상태에서 HealthKit을 못 읽기 때문에, 앱이 대신 읽어서 저장해 둬요.
final class HealthSync {
    static let shared = HealthSync()

    let store = HKHealthStore()

    private let distanceType = HKQuantityType(.distanceWalkingRunning)
    /// GPS 경로 (야외 러닝만 있어요)
    private let routeType = HKSeriesType.workoutRoute()

    private var readTypes: Set<HKObjectType> {
        [HKObjectType.workoutType(), distanceType, routeType]
    }

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// 처음 한 번만 권한 창이 떠요. 이미 물어봤으면 조용히 넘어가요.
    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    /// 이번 달·이번 주 계산에 필요한 러닝 기록과, 날짜 제한 없이 가장 최근 러닝 하나("지난 러닝")를 읽어 저장
    /// 운동 저장·경로 저장 알림과 앱 열기가 거의 동시에 오면 같은 동기화가 여러 번 돌아요.
    /// 이미 돌고 있으면 새로 시작하지 않고 그 결과를 같이 기다려요.
    private let gate = SyncGate()

    @discardableResult
    func sync(now: Date = .now) async throws -> [RunRecord] {
        guard isAvailable else { return [] }
        return try await gate.run { try await self.performSync(now: now) }
    }

    private func performSync(now: Date) async throws -> [RunRecord] {

        let cal = Calendar.runCalendar
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? now
        let weekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let since = min(monthStart, weekStart)

        // 1) 이번 달·이번 주 누적에 필요한 기간의 러닝 전부
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .running),
            HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate),
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)]
        )
        var workouts = try await descriptor.result(for: store)

        // 2) "지난 러닝": 날짜 제한 없이 가장 최근 러닝 하나 (몇 달 전 기록이어도 보여줘요)
        let latestDescriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForWorkouts(with: .running))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        if let latest = try await latestDescriptor.result(for: store).first,
           !workouts.contains(where: { $0.uuid == latest.uuid }) {
            workouts.append(latest)
        }
        let records = workouts.map(makeRecord)

        SharedStore.saveRuns(records, updatedAt: now)
        // 경로는 실패해도 거리 기록은 그대로 저장돼요
        SharedStore.saveRoutes(await syncRoutes(for: workouts, now: now))
        WidgetCenter.shared.reloadAllTimelines()
        return records
    }

    // MARK: 경로

    /// 가장 최근 러닝 3개의 경로만 읽어 줄여서 저장. 이미 저장된 경로는 다시 읽지 않아요.
    /// (지난 러닝이 실내였다가 경로가 늦게 들어오는 경우를 위해 3개를 둬요)
    private func syncRoutes(for workouts: [HKWorkout], now: Date) async -> [RunRoute] {
        let recent = workouts.filter { $0.endDate <= now }.sorted { $0.endDate > $1.endDate }.prefix(3)
        let saved = Dictionary(SharedStore.loadRoutes().map { ($0.runID, $0) }, uniquingKeysWith: { a, _ in a })

        var result: [RunRoute] = []
        for workout in recent {
            if let route = saved[workout.uuid], route.points.count >= 2 {
                result.append(route)
                continue
            }
            // 실내 러닝이거나, 애플워치에서 경로가 아직 안 넘어왔으면 비어 있어요 (나중에 다시 시도)
            guard let coords = try? await locations(for: workout), coords.count >= 2 else { continue }
            let points = RouteMath.reduce(coords)
            if points.count >= 2 {
                result.append(RunRoute(runID: workout.uuid, end: workout.endDate, points: points))
            }
        }
        return result
    }

    /// 운동 하나에 연결된 경로(HKWorkoutRoute)들의 GPS 좌표 전부
    private func locations(for workout: HKWorkout) async throws -> [RouteMath.LatLon] {
        let routes: [HKWorkoutRoute] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: routeType,
                predicate: HKQuery.predicateForObjects(from: workout),
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (samples as? [HKWorkoutRoute]) ?? [])
                }
            }
            store.execute(query)
        }

        var coords: [RouteMath.LatLon] = []
        coords.reserveCapacity(routes.count * 2000)
        for route in routes {
            let batch = try await locations(in: route)
            coords += batch
                .filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 } // 많이 튄 점 제외
                .map { RouteMath.LatLon(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        }
        return coords
    }

    /// HKWorkoutRouteQuery는 좌표를 여러 번 나눠서 주고, 마지막에 done = true를 줘요.
    private func locations(in route: HKWorkoutRoute) async throws -> [CLLocation] {
        final class Collector: @unchecked Sendable {
            var locations: [CLLocation] = []
            var finished = false
        }
        let collector = Collector()
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKWorkoutRouteQuery(route: route) { _, batch, done, error in
                guard !collector.finished else { return }
                if let error {
                    collector.finished = true
                    continuation.resume(throwing: error)
                    return
                }
                collector.locations += batch ?? []
                if done {
                    collector.finished = true
                    continuation.resume(returning: collector.locations)
                }
            }
            store.execute(query)
        }
    }

    private func makeRecord(_ w: HKWorkout) -> RunRecord {
        let meters = w.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter())
            ?? w.totalDistance?.doubleValue(for: .meter())
            ?? 0

        return RunRecord(id: w.uuid, start: w.startDate, end: w.endDate,
                         distanceMeters: meters, duration: w.duration)
    }

    /// 새 운동 기록이 저장되면 앱을 깨워 동기화 (폰 잠금이 풀려 있을 때만 동작).
    /// 앱 실행 때마다(didFinishLaunching) 한 번 호출해야 해요.
    func startObserving() {
        guard isAvailable else { return }
        let workoutType = HKObjectType.workoutType()

        let query = HKObserverQuery(sampleType: workoutType, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            Task {
                _ = try? await HealthSync.shared.sync()
                completion()
            }
        }
        store.execute(query)

        // 애플워치 경로는 운동 기록보다 늦게 들어올 수 있어서 경로 저장도 따로 지켜봐요
        let routeQuery = HKObserverQuery(sampleType: routeType, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            Task {
                _ = try? await HealthSync.shared.sync()
                completion()
            }
        }
        store.execute(routeQuery)

        // "Background Delivery" 권한(README 참고)이 있을 때만 성공해요. 없어도 앱을 열면 동기화돼요.
        store.enableBackgroundDelivery(for: workoutType, frequency: .immediate) { success, error in
            if let error { print("[HealthSync] background delivery 꺼짐:", error.localizedDescription) }
        }
    }
}

/// 동시에 들어온 동기화 요청을 하나로 합쳐요
private actor SyncGate {
    private var current: Task<[RunRecord], Error>?

    func run(_ work: @escaping @Sendable () async throws -> [RunRecord]) async throws -> [RunRecord] {
        if let current { return try await current.value }
        let task = Task { try await work() }
        current = task
        defer { current = nil }
        return try await task.value
    }
}
