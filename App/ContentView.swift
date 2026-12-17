import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    // 미리보기 옵션
    @State private var useSample = false
    @State private var sampleRanToday = false
    @State private var sampleNight = false

    private var previewDate: Date {
        if useSample { return SampleData.date(hour: sampleNight ? 22 : (sampleRanToday ? 9 : 7)) }
        return .now
    }

    private var previewRuns: [RunRecord] {
        useSample ? SampleData.runs(ranToday: sampleRanToday, reference: previewDate) : model.runs
    }

    private var previewWeather: WeatherSnapshot? {
        useSample ? SampleData.weather(reference: previewDate) : model.weather
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    standbyPreview
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.black)
                    Toggle("더미 데이터로 보기", isOn: $useSample)
                    if useSample {
                        Toggle("오늘 달림 (러닝 후 화면)", isOn: $sampleRanToday)
                        Toggle("밤 (시스템 야간 모드 흉내)", isOn: $sampleNight)
                    }
                } header: {
                    Text("스탠바이 미리보기")
                }

                Section("상태") {
                    LabeledContent("마지막 거리 동기화") {
                        Text(model.lastSync.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "아직 없음")
                    }
                    LabeledContent("날씨 받은 시각") {
                        Text(model.weather.map { $0.fetchedAt.formatted(date: .omitted, time: .shortened) } ?? "아직 없음")
                    }
                    if model.usingDefaultLocation {
                        Text("위치 권한이 없어서 대구 중심 좌표로 날씨를 받고 있어요.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let message = model.message {
                        Text(message).font(.footnote).foregroundStyle(.orange)
                    }
                    Button {
                        Task { await model.refreshAll() }
                    } label: {
                        HStack {
                            Text("지금 동기화")
                            if model.isRefreshing { Spacer(); ProgressView() }
                        }
                    }
                }

                Section("설정") {
                    Stepper("아침 기준 시각: \(model.morningHour)시", value: $model.morningHour, in: 4...11)
                }

                Section("스탠바이에 넣는 법") {
                    Text("1. 아이폰을 충전기에 꽂고 가로로 눕혀 두면 스탠바이가 켜져요.\n2. 왼쪽 위젯을 길게 눌러 + 로 '러닝 거리'를 추가해요.\n3. 오른쪽 위젯에는 '러닝 날씨'를 추가해요.")
                        .font(.footnote)
                }

                Section {
                    Link("날씨 데이터: Open-Meteo.com (CC BY 4.0)", destination: URL(string: "https://open-meteo.com/")!)
                        .font(.footnote)
                }
            }
            .navigationTitle("러닝 스탠바이")
            .refreshable { await model.refreshAll() }
        }
    }

    /// 스탠바이처럼 작은 위젯 두 개를 좌우로
    private var standbyPreview: some View {
        let palette: RunPalette = (useSample && sampleNight) ? .night : .day
        let summary = RunSummary.make(runs: previewRuns, at: previewDate)
        return HStack(spacing: 12) {
            StatsView(summary: summary, date: previewDate, palette: palette,
                      lastSync: useSample ? previewDate : model.lastSync)
                .padding(14)
                .aspectRatio(1, contentMode: .fit)
                .background(palette.background, in: RoundedRectangle(cornerRadius: 22))
            WeatherView(weather: previewWeather, date: previewDate,
                        ranToday: summary.today != nil, palette: palette)
                .padding(14)
                .aspectRatio(1, contentMode: .fit)
                .background(palette.background, in: RoundedRectangle(cornerRadius: 22))
        }
        .padding(12)
        .background(Color.black)
    }
}

#Preview {
    ContentView().environmentObject(AppModel())
}
