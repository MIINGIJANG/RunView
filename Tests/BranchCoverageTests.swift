import XCTest
import CoreGraphics
import SwiftUI
import WidgetKit

/// 화이트박스 테스트 (분기 커버리지): Shared 폴더의 로직 함수마다 if·guard·삼항·switch·min/max 자르기의
/// 모든 갈래를 적어도 한 번씩 지나가게 만든 테스트예요. 기존 RunLogicTests가 이미 지나가는 갈래는 [기존]으로 표시했어요.
///
/// | 함수 | 갈래 | 테스트 |
/// |---|---|---|
/// | RunSummary.make | 미래 기록 제외 · 중복 제외 · 최근 기록 갱신/유지 · 이번 달 안/밖 · 이번 주 안/밖 · 오늘 안/밖 · 오늘 기록 0개/여러 개(정렬) | testSummary* |
/// | TodayRun.paceSecondsPerKm | 0.05km 이하 nil / 초과 | testTodayPaceBoundary |
/// | Format.duration | 1시간 이상 / 미만, 반올림 | testDurationBranches |
/// | Format.hoursMinutes | 음수 자르기, 30초 반올림 경계 | testHoursMinutesBranches |
/// | Format.pace | nil · 무한대 · NaN · 정상 · 반올림 | testPaceBranches |
/// | Format.runDay | 오늘 · 미래(끝난 시각이 지금보다 뒤) · 지난날 [기존] | testRunDayFuture |
/// | RouteMath.project | 빈 입력 / 정상 [기존] | testProjectEmpty |
/// | RouteMath.dropClose | 빈 입력 · 점 1개 · 먼 점 · 가까운 중간 점 · 가까운 마지막 점(앞에 2개 이상/1개) | testDropClose* |
/// | RouteMath.simplify(tolerance:) | 점 2개 이하 · 오차 이하 버림 · 초과 남김 [기존] | testSimplifyTinyInput |
/// | RouteMath.importance | 빈 입력 · 1·2개 · 일직선 · 부모 값으로 자르기(cap) | testImportance* |
/// | RouteMath.simplify(maxCount:) | 점 2개 이하 · maxCount 2 미만 · 개수 안/넘침 · minTolerance | testSimplifyMaxCount* |
/// | RouteMath.uniformSample | 이미 적음 · count 2 미만 · 고르게 뽑기 | testUniformSample |
/// | RouteMath.fit | 가로·세로 둘 다 [기존] · 가로만 · 세로만 · 점 하나 [기존] | testFitLineCases |
/// | RouteMath.roundedPath | 점 2개 미만 · 정확히 2개 · 겹친 점(길이 0) | testRoundedPathBranches |
/// | RouteMath.densePoints | 점 2개 미만 · 직선 · 겹친 점 | testDensePointsBranches |
/// | RouteMath.length / partial | 빈 입력 · 전체 길이 0 · 음수 비율 · 길이 0 구간 | testPartialEdgeCases |
/// | RouteMath.distanceToSegment | 시작=끝 · 앞쪽 밖 · 뒤쪽 밖 · 안쪽 | testDistanceToSegment |
/// | RouteMath.trackLane | 점 개수, track 캐시 | testTrackLane |
/// | RunRoute.find / latest | 기록 없음 · 점 1개 경로 · 같은 id 중복 | testRouteLookupEdges |
/// | ConstellationRoute.stars | 빈 입력 · 12개 상한·양 끝 유지 | testConstellationStars |
/// | StarCache | 처음 계산 · 같은 크기 재사용 · 크기 바뀌면 다시 계산 | testStarCache |
/// | DrawEase.starIn / lineIn | 위젯(nil) · 시작 전 · 도중 · 끝 | testDrawEase |
/// | RunPalette.make | 풀 컬러 다크 · 풀 컬러 라이트 · 풀 컬러 아님 | testPaletteMake |
final class BranchCoverageTests: XCTestCase {
    let cal = Calendar.runCalendar

    func day(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))!
    }

    func run(_ start: Date, km: Double, minutes: Double, id: UUID = UUID()) -> RunRecord {
        RunRecord(id: id, start: start, end: start.addingTimeInterval(minutes * 60),
                  distanceMeters: km * 1000, duration: minutes * 60)
    }

    let rect100 = CGRect(x: 0, y: 0, width: 100, height: 100)

    // MARK: - RunSummary.make

    func testSummaryExcludesFutureAndDuplicates() {
        let id = UUID()
        let past = run(day(11, 6), km: 5, minutes: 30, id: id)
        let future = run(day(11, 21), km: 9, minutes: 50)              // 지금(20시)보다 늦게 끝남
        let s = RunSummary.make(runs: [past, past, future], at: day(11, 20))
        XCTAssertEqual(s.monthCount, 1, "같은 기록 두 번 + 아직 안 끝난 기록은 한 번만")
        XCTAssertEqual(s.monthKm, 5, accuracy: 0.0001)
        XCTAssertEqual(s.lastRun?.id, id)
    }

    func testSummaryLastRunUpdatedAndKeptInAnyOrder() {
        let early = run(day(9, 7), km: 4, minutes: 25)
        let late = run(day(10, 7), km: 6, minutes: 35)
        XCTAssertEqual(RunSummary.make(runs: [early, late], at: day(11, 9)).lastRun?.id, late.id, "뒤에 온 더 최근 기록으로 갱신")
        XCTAssertEqual(RunSummary.make(runs: [late, early], at: day(11, 9)).lastRun?.id, late.id, "뒤에 온 예전 기록으로는 안 바뀜")
    }

    func testSummaryMonthWeekTodayBuckets() {
        // 2026-12-11(금) 9시 기준: 이번 주는 12월 7일(월)부터
        let lastMonth = run(day(28, 7, month: 11), km: 1, minutes: 6)   // 달 밖, 주 밖
        let monthOnly = run(day(3, 7), km: 2, minutes: 12)              // 달 안, 주 밖
        let weekOnly = run(day(8, 7), km: 3, minutes: 18)               // 주 안, 오늘 밖
        let today = run(day(11, 6), km: 4, minutes: 24)                 // 오늘
        let s = RunSummary.make(runs: [lastMonth, monthOnly, weekOnly, today], at: day(11, 9))
        XCTAssertEqual(s.monthKm, 9, accuracy: 0.0001)
        XCTAssertEqual(s.monthCount, 3)
        XCTAssertEqual(s.weekKm, 7, accuracy: 0.0001)
        XCTAssertEqual(s.weekCount, 2)
        XCTAssertEqual(s.today?.count, 1)
        XCTAssertEqual(s.today?.distanceKm ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(Set(s.monthRunDays.keys), [3, 8, 11])
    }

    func testSummaryTodayRunsSortedByEnd() {
        let evening = run(day(11, 18), km: 3, minutes: 15)
        let morning = run(day(11, 6), km: 5, minutes: 30)
        let t = RunSummary.make(runs: [evening, morning], at: day(11, 20)).today
        XCTAssertEqual(t?.runIDs, [morning.id, evening.id], "넣은 순서와 상관없이 끝난 시각 순")
        XCTAssertEqual(t?.lastEnd, evening.end)
        XCTAssertEqual(t?.duration ?? 0, 45 * 60, accuracy: 0.001)
    }

    func testTodayPaceBoundary() {
        let atLimit = RunSummary.TodayRun(count: 1, distanceKm: 0.05, duration: 60, lastEnd: .now)
        let above = RunSummary.TodayRun(count: 1, distanceKm: 0.06, duration: 60, lastEnd: .now)
        XCTAssertNil(atLimit.paceSecondsPerKm, "0.05km는 너무 짧아서 페이스 없음")
        XCTAssertEqual(above.paceSecondsPerKm ?? 0, 1000, accuracy: 0.001)
    }

    // MARK: - Format

    func testDurationBranches() {
        XCTAssertEqual(Format.duration(3725), "1:02:05")
        XCTAssertEqual(Format.duration(65), "1:05")
        XCTAssertEqual(Format.duration(59.6), "1:00", "초는 반올림")
        XCTAssertEqual(Format.duration(0), "0:00")
    }

    func testHoursMinutesBranches() {
        XCTAssertEqual(Format.hoursMinutes(-30), "0h 00m", "음수는 0으로")
        XCTAssertEqual(Format.hoursMinutes(29), "0h 00m")
        XCTAssertEqual(Format.hoursMinutes(30), "0h 01m", "30초부터 1분으로 반올림")
        XCTAssertEqual(Format.hoursMinutes(2 * 3600 + 59 * 60 + 40), "3h 00m")
    }

    func testPaceBranches() {
        XCTAssertEqual(Format.pace(nil), "--")
        XCTAssertEqual(Format.pace(.infinity), "--")
        XCTAssertEqual(Format.pace(.nan), "--")
        XCTAssertEqual(Format.pace(321), "5m 21s")
        XCTAssertEqual(Format.pace(0), "0m 00s")
        XCTAssertEqual(Format.pace(59.5), "1m 00s")
    }

    func testRunDayFuture() {
        XCTAssertEqual(Format.runDay(day(12, 7), now: day(11, 9)), "오늘", "시계가 어긋나 끝난 시각이 미래여도 오늘")
        XCTAssertEqual(Format.km(0), "0.00")
        XCTAssertEqual(Format.km(3.14159), "3.14")
    }

    // MARK: - RouteMath: 줄이기

    func testProjectEmpty() {
        XCTAssertEqual(RouteMath.project([]), [])
    }

    func testDropCloseEmptyAndSingle() {
        XCTAssertEqual(RouteMath.dropClose([], minDistance: 1), [])
        let a = RoutePoint(x: 0, y: 0)
        XCTAssertEqual(RouteMath.dropClose([a], minDistance: 1), [a])
    }

    func testDropCloseMiddleAndLastPoints() {
        let p0 = RoutePoint(x: 0, y: 0), near = RoutePoint(x: 0.5, y: 0), far = RoutePoint(x: 10, y: 0)
        XCTAssertEqual(RouteMath.dropClose([p0, near, far], minDistance: 1), [p0, far], "가까운 중간 점은 버림")
        let lastNear = RoutePoint(x: 10.5, y: 0)
        XCTAssertEqual(RouteMath.dropClose([p0, far, lastNear], minDistance: 1), [p0, lastNear], "가까운 마지막 점은 앞 점을 대신")
        XCTAssertEqual(RouteMath.dropClose([p0, near], minDistance: 1), [p0, near], "점이 하나뿐이면 마지막 점은 덧붙임")
    }

    func testSimplifyTinyInput() {
        let two = [RoutePoint(x: 0, y: 0), RoutePoint(x: 5, y: 5)]
        XCTAssertEqual(RouteMath.simplify(two, tolerance: 1), two)
        XCTAssertEqual(RouteMath.simplify([], tolerance: 1), [])
    }

    func testImportanceSmallInputs() {
        XCTAssertEqual(RouteMath.importance([]), [])
        XCTAssertEqual(RouteMath.importance([RoutePoint(x: 1, y: 1)]), [.infinity])
        XCTAssertEqual(RouteMath.importance([RoutePoint(x: 0, y: 0), RoutePoint(x: 1, y: 1)]), [.infinity, .infinity])
        let line = [RoutePoint(x: 0, y: 0), RoutePoint(x: 5, y: 0), RoutePoint(x: 10, y: 0)]
        XCTAssertEqual(RouteMath.importance(line), [.infinity, 0, .infinity])
    }

    func testImportanceCapsChildByParent() {
        // (5,3)이 먼저 뽑히고(3), 그 왼쪽 구간에서 (4,-2)의 거리는 3.77이지만 부모 값 3으로 잘려요
        let p = [RoutePoint(x: 0, y: 0), RoutePoint(x: 4, y: -2), RoutePoint(x: 5, y: 3), RoutePoint(x: 10, y: 0)]
        let imp = RouteMath.importance(p)
        XCTAssertEqual(imp[2], 3, accuracy: 0.0001)
        XCTAssertEqual(imp[1], 3, accuracy: 0.0001, "자식은 부모보다 클 수 없음")
        XCTAssertEqual(RouteMath.simplify(p, tolerance: 3.5), [p[0], p[3]], "부모가 탈락하면 자식도 같이 탈락")
        XCTAssertEqual(p.indices.filter { imp[$0] > 3.5 }.map { p[$0] }, [p[0], p[3]])
    }

    func testSimplifyMaxCountGuards() {
        let pts = (0..<5).map { RoutePoint(x: Float($0), y: Float($0 % 2) * 10) }
        XCTAssertEqual(RouteMath.simplify(Array(pts.prefix(2)), maxCount: 12), Array(pts.prefix(2)), "점 2개 이하는 그대로")
        XCTAssertEqual(RouteMath.simplify(pts, maxCount: 1), [pts[0]], "2개 미만이면 앞에서 그만큼만")
        XCTAssertEqual(RouteMath.simplify(pts, maxCount: 0), [])
        XCTAssertEqual(RouteMath.simplify(pts, maxCount: -3), [])
    }

    func testSimplifyMaxCountWithinAndOverLimit() {
        let pts = (0..<9).map { RoutePoint(x: Float($0) * 10, y: Float($0 % 2) * 10) }   // 지그재그
        XCTAssertEqual(RouteMath.simplify(pts, maxCount: 50), pts, "상한 안이면 전부")
        let capped = RouteMath.simplify(pts, maxCount: 4)
        XCTAssertEqual(capped.count, 4)
        XCTAssertEqual(capped.first, pts.first)
        XCTAssertEqual(capped.last, pts.last)
        XCTAssertEqual(capped, capped.sorted { $0.x < $1.x }, "고른 뒤에도 원래 순서")
        let line = (0..<6).map { RoutePoint(x: Float($0), y: 0) }
        XCTAssertEqual(RouteMath.simplify(line, maxCount: 12, minTolerance: 0.5), [line[0], line[5]], "minTolerance 이하 점은 버림")
    }

    func testUniformSample() {
        let pts = (0..<5).map { RoutePoint(x: Float($0), y: 0) }
        XCTAssertEqual(RouteMath.uniformSample(pts, count: 5), pts)
        XCTAssertEqual(RouteMath.uniformSample(pts, count: 9), pts)
        XCTAssertEqual(RouteMath.uniformSample(pts, count: 1), pts, "2개 미만은 뽑지 않음")
        XCTAssertEqual(RouteMath.uniformSample(pts, count: 3), [pts[0], pts[2], pts[4]])
    }

    // MARK: - RouteMath: 그리기

    func testFitLineCases() {
        let horizontal = RouteMath.fit([RoutePoint(x: 0, y: 0), RoutePoint(x: 10, y: 0)], in: rect100)
        XCTAssertEqual(horizontal, [CGPoint(x: 0, y: 50), CGPoint(x: 100, y: 50)], "동서로만 뛴 코스")
        let vertical = RouteMath.fit([RoutePoint(x: 0, y: 0), RoutePoint(x: 0, y: 10)], in: rect100)
        XCTAssertEqual(vertical, [CGPoint(x: 50, y: 100), CGPoint(x: 50, y: 0)], "남북으로만 뛴 코스, 북쪽이 위")
    }

    func testRoundedPathBranches() {
        XCTAssertTrue(RouteMath.roundedPath([], in: rect100).isEmpty)
        XCTAssertTrue(RouteMath.roundedPath([CGPoint(x: 1, y: 1)], in: rect100).isEmpty)
        let two = RouteMath.roundedPath([CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 50)], in: rect100)
        XCTAssertFalse(two.isEmpty)
        let dup = RouteMath.roundedPath([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 0)], in: rect100)
        XCTAssertEqual(dup.boundingRect.width, 50, accuracy: 0.001, "겹친 점은 건너뛰고 끝까지 그림")
    }

    func testDensePointsBranches() {
        let one = [CGPoint(x: 3, y: 3)]
        XCTAssertEqual(RouteMath.densePoints(one, in: rect100, step: 1), one)
        let line = RouteMath.densePoints([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)], in: rect100, step: 2)
        XCTAssertEqual(line.count, 6, "10pt를 2pt 간격으로: 시작 + 5점")
        XCTAssertEqual(line.last, CGPoint(x: 10, y: 0))
        let dup = RouteMath.densePoints([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)], in: rect100, step: 5)
        XCTAssertEqual(dup.last, CGPoint(x: 10, y: 0), "겹친 점이 있어도 끝까지")
    }

    func testPartialEdgeCases() {
        XCTAssertEqual(RouteMath.length([]), 0)
        let same = [CGPoint(x: 5, y: 5), CGPoint(x: 5, y: 5)]
        XCTAssertEqual(RouteMath.partial(same, fraction: 0.5), [CGPoint(x: 5, y: 5)], "전체 길이 0")
        let pts = [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)]
        XCTAssertEqual(RouteMath.partial(pts, fraction: -1).last, CGPoint(x: 0, y: 0), "음수는 0으로")
        XCTAssertEqual(RouteMath.partial(pts, fraction: 0).last, CGPoint(x: 0, y: 0), "길이 0 구간에서 멈춤")
        XCTAssertEqual(RouteMath.partial(pts, fraction: 0.5).last, CGPoint(x: 5, y: 0), "길이 0 구간은 지나감")
    }

    func testDistanceToSegment() {
        let a = RoutePoint(x: 0, y: 0), b = RoutePoint(x: 10, y: 0)
        XCTAssertEqual(RouteMath.distanceToSegment(RoutePoint(x: 3, y: 4), a, a), 5, accuracy: 0.0001, "시작=끝이면 점까지 거리")
        XCTAssertEqual(RouteMath.distanceToSegment(RoutePoint(x: -3, y: 4), a, b), 5, accuracy: 0.0001, "앞쪽 밖")
        XCTAssertEqual(RouteMath.distanceToSegment(RoutePoint(x: 13, y: 4), a, b), 5, accuracy: 0.0001, "뒤쪽 밖")
        XCTAssertEqual(RouteMath.distanceToSegment(RoutePoint(x: 5, y: -2), a, b), 2, accuracy: 0.0001, "안쪽")
    }

    func testTrackLane() {
        XCTAssertEqual(RouteMath.trackLane().count, 9 + 32 + 8 + (32 - RouteMath.trackStopShort))
        XCTAssertEqual(RouteMath.track, RouteMath.trackLane())
        XCTAssertNotEqual(RouteMath.trackLane(offset: 5), RouteMath.track, "바깥 레인은 모양이 달라요")
    }

    // MARK: - 경로 찾기

    func testRouteLookupEdges() {
        let r = run(day(11, 6), km: 5, minutes: 30)
        let onePoint = RunRoute(runID: r.id, end: r.end, points: [RoutePoint(x: 0, y: 0)])
        XCTAssertNil(RunRoute.find(for: r, in: [onePoint]), "점 1개는 경로가 아님")
        let today = RunSummary.make(runs: [r], at: day(11, 9)).today
        XCTAssertNil(RunRoute.latest(for: today, in: [onePoint]))
        let good = RunRoute(runID: r.id, end: r.end, points: [RoutePoint(x: 0, y: 0), RoutePoint(x: 5, y: 5)])
        XCTAssertEqual(RunRoute.latest(for: today, in: [good, onePoint]), good, "같은 id가 두 번 있으면 앞의 것")
    }

    // MARK: - 별자리

    func testConstellationStars() {
        XCTAssertEqual(ConstellationRoute.stars([], in: rect100), [])
        let zigzag = (0..<60).map { CGPoint(x: CGFloat($0) * 1.5, y: $0 % 2 == 0 ? 10 : 90) }   // 0.5 단위라 Float로 바꿔도 값이 그대로
        let s = ConstellationRoute.stars(zigzag, in: rect100)
        XCTAssertLessThanOrEqual(s.count, 12, "별은 최대 12개")
        XCTAssertEqual(s.first, zigzag.first)
        XCTAssertEqual(s.last, zigzag.last)
    }

    func testStarCache() {
        let cache = StarCache()
        let pts = [RoutePoint(x: 0, y: 0), RoutePoint(x: 5, y: 5)]
        var calls = 0
        let compute = { () -> [CGPoint] in calls += 1; return [CGPoint(x: CGFloat(calls), y: 0)] }
        let first = cache.stars(points: pts, size: CGSize(width: 40, height: 40), compute: compute)
        let again = cache.stars(points: pts, size: CGSize(width: 40, height: 40), compute: compute)
        XCTAssertEqual(calls, 1, "같은 경로·같은 크기면 다시 계산하지 않음")
        XCTAssertEqual(first, again)
        _ = cache.stars(points: pts, size: CGSize(width: 80, height: 40), compute: compute)
        XCTAssertEqual(calls, 2, "크기가 바뀌면 다시 계산")
        _ = cache.stars(points: pts + [RoutePoint(x: 9, y: 9)], size: CGSize(width: 80, height: 40), compute: compute)
        XCTAssertEqual(calls, 3, "경로가 바뀌면 다시 계산")
    }

    func testDrawEase() {
        XCTAssertEqual(DrawEase.starIn(nil, delay: 1).0, 1, "위젯은 완성된 모습")
        XCTAssertEqual(DrawEase.starIn(nil, delay: 1).1, 1)
        XCTAssertEqual(DrawEase.starIn(0.5, delay: 1).1, 0, "시작 전엔 안 보임")
        XCTAssertEqual(DrawEase.starIn(1 + 0.45, delay: 1).0, 1, accuracy: 0.0001, "끝나면 원래 크기")
        let mid = DrawEase.starIn(1 + 0.135, delay: 1)   // 30% 지점
        XCTAssertEqual(Double(mid.0), 0.9071, accuracy: 0.001)
        XCTAssertEqual(mid.1, 0.5, accuracy: 0.0001)
        XCTAssertEqual(DrawEase.lineIn(nil, delay: 0), 1)
        XCTAssertEqual(DrawEase.lineIn(0, delay: 1), 0)
        XCTAssertEqual(Double(DrawEase.lineIn(1 + 0.175, delay: 1)), 0.75, accuracy: 0.0001, "절반 시간에 75%")
        XCTAssertEqual(DrawEase.lineIn(9, delay: 1), 1)
    }

    // MARK: - 색

    func testPaletteMake() {
        XCTAssertFalse(RunPalette.make(.fullColor, .dark).isLight)
        XCTAssertEqual(RunPalette.make(.fullColor, .dark).background, RunPalette.day.background)
        XCTAssertTrue(RunPalette.make(.fullColor, .light).isLight)
        XCTAssertEqual(RunPalette.make(.accented, .light).accent, RunPalette.vibrant.accent, "풀 컬러가 아니면 흰 단색")
        XCTAssertEqual(RunPalette.make(.vibrant).background, RunPalette.vibrant.background)
    }
}
