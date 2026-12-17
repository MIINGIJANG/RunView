import XCTest

/// 화면 없이 돌아가는 로직 테스트 (Xcode에서 ⌘U, 시뮬레이터 대상)
/// 날짜는 모두 Calendar.runCalendar로 만들어서 Mac의 시간대와 상관없이 같은 결과가 나와요.
final class RunLogicTests: XCTestCase {
    let cal = Calendar.runCalendar

    /// 2026-12-11(금) h:m
    func day(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))!
    }

    func run(_ start: Date, km: Double, minutes: Double, hr: Double? = 150, id: UUID = UUID()) -> RunRecord {
        RunRecord(id: id, start: start, end: start.addingTimeInterval(minutes * 60),
                  distanceMeters: km * 1000, duration: minutes * 60, avgHeartRate: hr, energyKcal: nil)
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
        let runs = [run(day(11, 6), km: 5, minutes: 30, hr: 140),
                    run(day(11, 18), km: 3, minutes: 15, hr: 160)]
        let s = RunSummary.make(runs: runs, at: day(11, 20))
        XCTAssertEqual(s.today?.count, 2)
        XCTAssertEqual(s.today?.distanceKm ?? 0, 8, accuracy: 0.001)
        XCTAssertEqual(s.today?.duration ?? 0, 45 * 60, accuracy: 0.1)
        XCTAssertEqual(s.today?.avgHeartRate ?? 0, 150, accuracy: 0.1)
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

    // MARK: 날씨 우선순위

    func snapshot(days: [Int]) -> WeatherSnapshot {
        WeatherSnapshot(fetchedAt: day(11, 5), mornings: days.map {
            MorningWeather(time: day($0, 7), temperature: Double($0), apparentTemperature: Double($0) - 3,
                           windSpeed: 2, precipitationProbability: 10, weatherCode: 0)
        })
    }

    func testBeforeTenWithoutRunShowsTodayFirst() {
        let p = WeatherPick.choose(snapshot(days: [11, 12]), at: day(11, 6), ranToday: false)
        XCTAssertEqual(p.main?.shortTitle, "오늘 아침")
        XCTAssertEqual(p.main?.title, "오늘 아침 7시")
        XCTAssertEqual(p.other?.shortTitle, "내일 아침")
    }

    func testAfterRunOrAfterTenShowsTomorrowFirst() {
        let snap = snapshot(days: [11, 12])
        XCTAssertEqual(WeatherPick.choose(snap, at: day(11, 8), ranToday: true).main?.shortTitle, "내일 아침")
        XCTAssertEqual(WeatherPick.choose(snap, at: day(11, 10), ranToday: false).main?.shortTitle, "내일 아침")
        XCTAssertEqual(WeatherPick.choose(snap, at: day(11, 23), ranToday: false).main?.weather.temperature, 12)
    }

    func testAfterMidnightTodayMeansTheNewDay() {
        let p = WeatherPick.choose(snapshot(days: [11, 12, 13]), at: day(12, 1), ranToday: false)
        XCTAssertEqual(p.main?.weather.temperature, 12)
        XCTAssertEqual(p.main?.shortTitle, "오늘 아침")
    }

    func testFallsBackWhenPreferredDayMissing() {
        let p = WeatherPick.choose(snapshot(days: [11]), at: day(11, 22), ranToday: false)
        XCTAssertEqual(p.main?.shortTitle, "오늘 아침")
        XCTAssertNil(p.other)
        let none = WeatherPick.choose(nil, at: day(11, 22), ranToday: false)
        XCTAssertNil(none.main)
    }

    // MARK: Open-Meteo 응답 해석

    func testParseMorningsPicksHourAndMaxRainInWindow() throws {
        // 06~10시만 있는 작은 응답 (실제 응답과 같은 필드 이름)
        let json = """
        {"latitude":35.87,"longitude":128.6,"utc_offset_seconds":32400,"timezone":"Asia/Seoul",
         "hourly_units":{"time":"iso8601","temperature_2m":"°C"},
         "hourly":{"time":["2026-12-12T06:00","2026-12-12T07:00","2026-12-12T08:00","2026-12-12T09:00","2026-12-12T10:00"],
                   "temperature_2m":[-3.0,-2.4,-1.0,0.5,1.0],
                   "apparent_temperature":[-7.0,-6.2,-5.0,-3.0,-2.0],
                   "wind_speed_10m":[3.0,3.4,3.0,2.0,2.0],
                   "precipitation_probability":[5,10,40,20,80],
                   "weather_code":[1,3,61,3,3]}}
        """
        let r = try JSONDecoder().decode(WeatherClient.Response.self, from: Data(json.utf8))
        let m = WeatherClient.parseMornings(r, morningHour: 7)
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m[0].temperature, -2.4, accuracy: 0.01)
        XCTAssertEqual(m[0].apparentTemperature, -6.2, accuracy: 0.01)
        XCTAssertEqual(m[0].precipitationProbability, 40, "06~09시 중 최댓값")
        XCTAssertEqual(m[0].weatherCode, 3)
    }

    func testParseSkipsNullValues() throws {
        let json = """
        {"utc_offset_seconds":32400,
         "hourly":{"time":["2026-12-12T07:00","2026-12-13T07:00"],
                   "temperature_2m":[null,1.0],"apparent_temperature":[null,-2.0],
                   "wind_speed_10m":[null,null],"precipitation_probability":[null,null],"weather_code":[null,null]}}
        """
        let r = try JSONDecoder().decode(WeatherClient.Response.self, from: Data(json.utf8))
        let m = WeatherClient.parseMornings(r, morningHour: 7)
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m[0].windSpeed, 0)
        XCTAssertEqual(m[0].precipitationProbability, 0)
    }

    // MARK: 표시 형식

    func testFormats() {
        XCTAssertEqual(Format.duration(39.6 * 60), "39:36")
        XCTAssertEqual(Format.duration(3725), "1:02:05")
        XCTAssertEqual(Format.pace(321), "5'21\"")
        XCTAssertEqual(Format.km(41.66), "41.7")
        XCTAssertEqual(Format.km(123.4), "123")
        XCTAssertEqual(Format.temp(-0.4), "0°")
    }
}
