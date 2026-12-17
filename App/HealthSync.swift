import Foundation
import HealthKit
import WidgetKit

/// HealthKit에서 러닝 운동 기록을 읽어 App Group에 저장하는 담당.
/// 위젯은 잠금 상태에서 HealthKit을 못 읽기 때문에, 앱이 대신 읽어서 저장해 둬요.
final class HealthSync {
    static let shared = HealthSync()

    let store = HKHealthStore()

    private let distanceType = HKQuantityType(.distanceWalkingRunning)
    private let heartRateType = HKQuantityType(.heartRate)
    private let energyType = HKQuantityType(.activeEnergyBurned)

    private var readTypes: Set<HKObjectType> {
        [HKObjectType.workoutType(), distanceType, heartRateType, energyType]
    }

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// 처음 한 번만 권한 창이 떠요. 이미 물어봤으면 조용히 넘어가요.
    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    /// 이번 달·이번 주 계산에 필요한 기간의 러닝 기록을 읽어 저장
    @discardableResult
    func sync(now: Date = .now) async throws -> [RunRecord] {
        guard isAvailable else { return [] }

        let cal = Calendar.runCalendar
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? now
        let weekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let since = min(monthStart, weekStart)

        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .running),
            HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate),
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)]
        )
        let workouts = try await descriptor.result(for: store)
        let records = workouts.map(makeRecord)

        SharedStore.saveRuns(records, updatedAt: now)
        WidgetCenter.shared.reloadAllTimelines()
        return records
    }

    private func makeRecord(_ w: HKWorkout) -> RunRecord {
        let meters = w.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter())
            ?? w.totalDistance?.doubleValue(for: .meter())
            ?? 0
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let hr = w.statistics(for: heartRateType)?.averageQuantity()?.doubleValue(for: bpm)
        let kcal = w.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())

        return RunRecord(id: w.uuid, start: w.startDate, end: w.endDate,
                         distanceMeters: meters, duration: w.duration,
                         avgHeartRate: hr, energyKcal: kcal)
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

        // "Background Delivery" 권한(README 참고)이 있을 때만 성공해요. 없어도 앱을 열면 동기화돼요.
        store.enableBackgroundDelivery(for: workoutType, frequency: .immediate) { success, error in
            if let error { print("[HealthSync] background delivery 꺼짐:", error.localizedDescription) }
        }
    }
}
