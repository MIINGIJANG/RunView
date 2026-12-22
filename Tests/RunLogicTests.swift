import XCTest
import CoreGraphics

/// 화면 없이 돌아가는 로직 테스트 (Xcode에서 ⌘U, 시뮬레이터 대상)
/// 날짜는 모두 Calendar.runCalendar로 만들어서 Mac의 시간대와 상관없이 같은 결과가 나와요.
final class RunLogicTests: XCTestCase {
    let cal = Calendar.runCalendar

    /// 2026-12-11(금) h:m
    func day(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))!
    }

    func run(_ start: Date, km: Double, minutes: Double, id: UUID = UUID()) -> RunRecord {
        RunRecord(id: id, start: start, end: start.addingTimeInterval(minutes * 60),
                  distanceMeters: km * 1000, duration: minutes * 60)
    }

    // MARK: 러닝 전/후 전환

    func testNoRunsMeansBeforeModeWithZeros() {
        let s = RunSummary.make(runs: [], at: day(11, 7))
        XCTAssertNil(s.today)
        XCTAssertEqual(s.monthKm, 0)
        XCTAssertEqual(s.weekKm, 0)
        XCTAssertEqual(s.monthCount, 0)
    }

    func testRunTodaySwitchesToAfterMode() {
        let runs = [run(day(11, 6, 30), km: 7.4, minutes: 39.6)]
        XCTAssertNil(RunSummary.make(runs: runs, at: day(11, 6, 50)).today, "달리는 중(끝나기 전)엔 아직 러닝 전")
        let after = RunSummary.make(runs: runs, at: day(11, 9))
        XCTAssertEqual(after.today?.distanceKm ?? 0, 7.4, accuracy: 0.001)
        XCTAssertEqual(after.today?.count, 1)
    }

    func testTwoRunsTodayAreSummed() {
        let runs = [run(day(11, 6), km: 5, minutes: 30),
                    run(day(11, 18), km: 3, minutes: 15)]
        let s = RunSummary.make(runs: runs, at: day(11, 20))
        XCTAssertEqual(s.today?.count, 2)
        XCTAssertEqual(s.today?.distanceKm ?? 0, 8, accuracy: 0.001)
        XCTAssertEqual(s.today?.duration ?? 0, 45 * 60, accuracy: 0.1)
        XCTAssertEqual(s.today?.paceSecondsPerKm ?? 0, 45 * 60 / 8, accuracy: 0.1)
    }

    func testMidnightResetsToBeforeMode() {
        let runs = [run(day(10, 21), km: 6, minutes: 33)]
        XCTAssertNotNil(RunSummary.make(runs: runs, at: day(10, 23, 59)).today)
        XCTAssertNil(RunSummary.make(runs: runs, at: day(11, 0, 1)).today)
    }

    func testRunCrossingMidnightCountsForNewDay() {
        let runs = [run(day(10, 23, 50), km: 3, minutes: 20)]   // 00:10에 끝남
        XCTAssertNotNil(RunSummary.make(runs: runs, at: day(11, 1)).today)
    }

    func testDuplicateRecordsCountOnce() {
        let id = UUID()
        let r = run(day(9, 7), km: 10, minutes: 55, id: id)
        let s = RunSummary.make(runs: [r, r], at: day(11, 7))
        XCTAssertEqual(s.monthKm, 10, accuracy: 0.001)
        XCTAssertEqual(s.monthCount, 1)
    }

    func testWeekStartsMondayAndCanSpanPreviousMonth() {
        // 2026-12-01(화). 그 주 월요일은 11-30
        let runs = [run(day(30, 7, month: 11), km: 4, minutes: 25),
                    run(day(1, 7), km: 6, minutes: 33)]
        let s = RunSummary.make(runs: runs, at: day(2, 7))
        XCTAssertEqual(s.weekKm, 10, accuracy: 0.001, "이번 주엔 11/30 포함")
        XCTAssertEqual(s.monthKm, 6, accuracy: 0.001, "12월 누적엔 11/30 제외")
        // 12-11(금) 기준 이번 주는 12-07(월)부터
        let s2 = RunSummary.make(runs: [run(day(6, 7), km: 5, minutes: 30), run(day(7, 7), km: 8, minutes: 45)],
                                 at: day(11, 7))
        XCTAssertEqual(s2.weekKm, 8, accuracy: 0.001)
    }

    func testZeroDistanceRunHasNoPace() {
        let s = RunSummary.make(runs: [run(day(11, 6), km: 0, minutes: 30)], at: day(11, 8))
        XCTAssertNil(s.today?.paceSecondsPerKm)
        XCTAssertEqual(Format.pace(s.today?.paceSecondsPerKm), "--")
    }

    // MARK: 표시 형식

    func testFormats() {
        XCTAssertEqual(Format.duration(39.6 * 60), "39:36")
        XCTAssertEqual(Format.duration(3725), "1:02:05")
        XCTAssertEqual(Format.hoursMinutes(39.6 * 60), "0h 40m")
        XCTAssertEqual(Format.hoursMinutes(3725), "1h 02m")
        XCTAssertEqual(Format.hoursMinutes(30), "0h 01m")
        XCTAssertEqual(Format.pace(321), "5m 21s")
        XCTAssertEqual(Format.pace(420), "7m 00s")
        XCTAssertEqual(Format.km(41.666), "41.67")
        XCTAssertEqual(Format.km(123.4), "123.40")
        XCTAssertEqual(Format.km(7.4), "7.40")
    }

    // MARK: 경로

    func testProjectionGivesMetersFromStart() {
        let pts = RouteMath.project([.init(lat: 35.87, lon: 128.60), .init(lat: 35.871, lon: 128.60),
                                     .init(lat: 35.87, lon: 128.601)])
        XCTAssertEqual(pts[0], RoutePoint(x: 0, y: 0))
        XCTAssertEqual(Double(pts[1].y), 110.6, accuracy: 0.5)    // 위도 0.001° ≈ 110m 북쪽
        XCTAssertEqual(Double(pts[2].x), 90.2, accuracy: 0.5)     // 경도 0.001° × cos(35.87°) ≈ 90m 동쪽
    }

    func testStraightLineSimplifiesToTwoPoints() {
        let line = (0...100).map { RoutePoint(x: Float($0) * 10, y: 0) }
        XCTAssertEqual(RouteMath.simplify(line, tolerance: 2), [line.first!, line.last!])
    }

    func testImportanceMatchesSimplify() {
        // 중요도로 고른 점이 허용 오차마다 RDP 결과와 똑같아야 해요
        let pts = (0..<300).map { i -> RoutePoint in
            let t = Float(i) / 300 * 6 * .pi
            return RoutePoint(x: Float(i) * 3, y: sin(t) * 40 + sin(t * 3.7) * 9)
        }
        let imp = RouteMath.importance(pts)
        for tol: Float in [0.5, 2, 5, 12, 30] {
            let byImportance = pts.indices.filter { imp[$0] > tol }.map { pts[$0] }
            XCTAssertEqual(byImportance, RouteMath.simplify(pts, tolerance: tol), "tolerance \(tol)")
        }
    }

    func testSimplifyMaxCountKeepsEnds() {
        let pts = (0..<500).map { i in RoutePoint(x: Float(i), y: Float((i * 37) % 23)) }
        let out = RouteMath.simplify(pts, maxCount: 12)
        XCTAssertLessThanOrEqual(out.count, 12)
        XCTAssertEqual(out.first, pts.first)
        XCTAssertEqual(out.last, pts.last)
    }

    func testCornerIsKept() {
        let l = [RoutePoint(x: 0, y: 0), RoutePoint(x: 50, y: 0), RoutePoint(x: 100, y: 0),
                 RoutePoint(x: 100, y: 50), RoutePoint(x: 100, y: 100)]
        XCTAssertEqual(RouteMath.simplify(l, tolerance: 2),
                       [RoutePoint(x: 0, y: 0), RoutePoint(x: 100, y: 0), RoutePoint(x: 100, y: 100)])
    }

    func testLongRunIsCappedAndKeepsEnds() {
        // 1초마다 찍힌 2시간짜리 원형 코스 (점 7200개, 반지름 약 2km)
        let coords = (0..<7200).map { i -> RouteMath.LatLon in
            let t = Double(i) / 7200 * 2 * .pi
            return .init(lat: 35.87 + 0.018 * sin(t), lon: 128.60 + 0.022 * (1 - cos(t)))
        }
        let out = RouteMath.reduce(coords)
        XCTAssertLessThanOrEqual(out.count, RouteMath.maxPoints)
        XCTAssertGreaterThan(out.count, 20, "원 모양이 남을 만큼은 있어야 해요")
        XCTAssertEqual(out.first, RoutePoint(x: 0, y: 0))
    }

    func testStandingStillJitterIsDropped() {
        // 출발 전 제자리에서 1m 안쪽으로 흔들린 점 30개 + 북쪽으로 500m
        var coords = (0..<30).map { i in RouteMath.LatLon(lat: 35.87 + Double(i % 3) * 0.000005, lon: 128.60) }
        coords += (1...50).map { RouteMath.LatLon(lat: 35.87 + Double($0) * 0.00009, lon: 128.60) }
        let out = RouteMath.reduce(coords)
        XCTAssertEqual(out.count, 2)
        XCTAssertEqual(Double(out.last!.y), 497.6, accuracy: 2)
    }

    func testTinyInputsDoNotCrash() {
        XCTAssertEqual(RouteMath.reduce([]), [])
        XCTAssertEqual(RouteMath.reduce([.init(lat: 35.87, lon: 128.6)]).count, 1)
        XCTAssertEqual(RouteMath.fit([], in: CGRect(x: 0, y: 0, width: 100, height: 100)), [])
        XCTAssertEqual(RouteMath.partial([], fraction: 0.5), [])
        let one = RouteMath.fit([RoutePoint(x: 5, y: 5)], in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(one, [CGPoint(x: 50, y: 50)])
    }

    func testFitKeepsAspectAndPutsNorthUp() {
        // 동서 200m, 남북 100m 코스를 100×100 칸에 → 가로 100, 세로 50, 가운데 정렬
        let pts = [RoutePoint(x: 0, y: 0), RoutePoint(x: 200, y: 0), RoutePoint(x: 200, y: 100)]
        let fitted = RouteMath.fit(pts, in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(fitted[0].x, 0, accuracy: 0.001)
        XCTAssertEqual(fitted[0].y, 75, accuracy: 0.001)
        XCTAssertEqual(fitted[1].x, 100, accuracy: 0.001)
        XCTAssertEqual(fitted[2].y, 25, accuracy: 0.001, "북쪽(y 큰 값)이 화면 위")
    }

    func testPartialPathFollowsDistance() {
        let pts = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]
        XCTAssertEqual(RouteMath.length(pts), 200, accuracy: 0.001)
        XCTAssertEqual(RouteMath.partial(pts, fraction: 0).last, CGPoint(x: 0, y: 0))
        XCTAssertEqual(RouteMath.partial(pts, fraction: 0.25).last, CGPoint(x: 50, y: 0))
        XCTAssertEqual(RouteMath.partial(pts, fraction: 0.75).last, CGPoint(x: 100, y: 50))
        XCTAssertEqual(RouteMath.partial(pts, fraction: 1).last, CGPoint(x: 100, y: 100))
        XCTAssertEqual(RouteMath.partial(pts, fraction: 2).last, CGPoint(x: 100, y: 100), "1보다 크면 끝에서 멈춤")
    }

    func testLatestRouteSkipsIndoorRun() {
        let outdoor = UUID(), indoor = UUID()
        let runs = [run(day(11, 6), km: 5, minutes: 30, id: outdoor),
                    run(day(11, 18), km: 3, minutes: 15, id: indoor)]   // 저녁 러닝은 트레드밀
        let today = RunSummary.make(runs: runs, at: day(11, 20)).today
        XCTAssertEqual(today?.runIDs, [outdoor, indoor])
        let route = RunRoute(runID: outdoor, end: day(11, 6, 30),
                             points: [RoutePoint(x: 0, y: 0), RoutePoint(x: 10, y: 10)])
        XCTAssertEqual(RunRoute.latest(for: today, in: [route])?.runID, outdoor)
        XCTAssertNil(RunRoute.latest(for: nil, in: [route]), "러닝 전엔 경로 없음")
        XCTAssertNil(RunRoute.latest(for: today, in: []))
    }

    func testYesterdaysRouteIsNotShownToday() {
        let id = UUID()
        let runs = [run(day(10, 19), km: 6, minutes: 33, id: id)]
        let route = RunRoute(runID: id, end: day(10, 19, 33),
                             points: [RoutePoint(x: 0, y: 0), RoutePoint(x: 10, y: 10)])
        XCTAssertNotNil(RunRoute.latest(for: RunSummary.make(runs: runs, at: day(10, 22)).today, in: [route]))
        XCTAssertNil(RunRoute.latest(for: RunSummary.make(runs: runs, at: day(11, 7)).today, in: [route]))
    }

    func testRouteSurvivesSaveFormat() throws {
        let r = SampleData.route(reference: day(11, 9))
        let back = try JSONDecoder().decode(RunRoute.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(back, r)
        XCTAssertNotEqual(r.points.first, r.points.last, "더미 코스는 편도라 출발점과 도착점이 달라요")
    }

    func testCleanRemovesJitterKeepsCorner() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        // 오른쪽으로 가다 1pt씩 흔들리고, 끝에서 위로 꺾이는 선
        var pts = (0...50).map { CGPoint(x: CGFloat($0) * 2, y: $0 % 2 == 0 ? 50 : 51) }
        pts.append(CGPoint(x: 100, y: 0))
        let c = RouteMath.clean(pts, in: rect)
        XCTAssertEqual(c.count, 3, "흔들림은 지우고 시작·꺾임·끝만 남아요")
        XCTAssertEqual(c.first, pts.first)
        XCTAssertEqual(c.last, pts.last)
        XCTAssertFalse(RouteMath.roundedPath(c, in: rect).isEmpty)
    }

    // MARK: 지난 러닝

    func testLastRunIsMostRecentFinishedRun() {
        let a = run(day(9, 7), km: 10, minutes: 55)
        let b = run(day(10, 19), km: 6, minutes: 33)
        let running = run(day(11, 6, 30), km: 7.4, minutes: 39.6)   // 06:30 시작, 아직 달리는 중
        XCTAssertEqual(RunSummary.make(runs: [b, a, running], at: day(11, 6, 50)).lastRun?.id, b.id)
        XCTAssertEqual(RunSummary.make(runs: [b, a, running], at: day(11, 9)).lastRun?.id, running.id)
        XCTAssertNil(RunSummary.make(runs: [], at: day(11, 9)).lastRun)
    }

    func testLastRunFromLastMonthStillShows() {
        // 12월 1일 아침, 이번 달 기록은 없지만 11월 30일 기록은 "지난 러닝"으로 나와요
        let nov = run(day(30, 7, month: 11), km: 5, minutes: 30)
        let s = RunSummary.make(runs: [nov], at: day(1, 6))
        XCTAssertEqual(s.monthKm, 0)
        XCTAssertEqual(s.lastRun?.id, nov.id)
    }

    func testRunDayLabels() {
        XCTAssertEqual(Format.runDay(day(11, 6), now: day(11, 23)), "오늘")
        XCTAssertEqual(Format.runDay(day(10, 23, 50), now: day(11, 0, 10)), "12월 10일", "어제도 날짜로")
        XCTAssertEqual(Format.runDay(day(30, 7, month: 11), now: day(11, 9)), "11월 30일")
    }

    func testFindRouteForRun() {
        let outdoor = run(day(10, 7), km: 5, minutes: 30)
        let indoor = run(day(11, 7), km: 3, minutes: 15)
        let route = RunRoute(runID: outdoor.id, end: outdoor.end,
                             points: [RoutePoint(x: 0, y: 0), RoutePoint(x: 10, y: 10)])
        XCTAssertNotNil(RunRoute.find(for: outdoor, in: [route]))
        XCTAssertNil(RunRoute.find(for: indoor, in: [route]), "실내 러닝은 경로 없이 숫자만")
        XCTAssertNil(RunRoute.find(for: nil, in: [route]))
    }

    func testSampleRoutesMatchSampleRuns() {
        let ref = day(11, 9)
        let routes = SampleData.routes(reference: ref)
        for ranToday in [true, false] {
            let last = RunSummary.make(runs: SampleData.runs(ranToday: ranToday, reference: ref), at: ref).lastRun
            XCTAssertNotNil(RunRoute.find(for: last, in: routes), "더미 데이터의 지난 러닝엔 경로가 있어야 해요")
        }
    }

    // MARK: 누적 위젯 달력

    func testMonthRunDaysForCalendar() {
        let runs = [run(day(10, 6), km: 5, minutes: 30), run(day(10, 18), km: 3, minutes: 15),
                    run(day(3, 7), km: 8, minutes: 45),
                    run(day(30, 7, month: 11), km: 6, minutes: 33)]   // 지난달은 빠져요
        let s = RunSummary.make(runs: runs, at: day(11, 9))
        XCTAssertEqual(Set(s.monthRunDays.keys), [3, 10])
        XCTAssertEqual(s.monthRunDays[10] ?? 0, 8, accuracy: 0.001, "같은 날 두 번이면 합계")
    }
}
