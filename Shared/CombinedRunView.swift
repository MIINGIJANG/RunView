import SwiftUI

/// 지난 러닝 + 누적을 한 칸에 (위젯의 중간·특대형과 앱 화면이 같이 써요)
/// - medium: 왼쪽 누적, 오른쪽 지난 러닝, 로고는 가운데 아래 하나
/// - extraLarge: 위 누적(로고 없음), 아래 지난 러닝. 배율은 크기에서 계산 (아이폰 342×554면 약 1.8배)
struct CombinedRunView: View {
    enum Layout { case medium, extraLarge }
    let layout: Layout
    let summary: RunSummary
    let route: RunRoute?
    let date: Date
    let palette: RunPalette
    var lastSync: Date? = .distantPast

    var body: some View {
        let last = LastRunView(run: summary.lastRun, route: route, date: date, palette: palette, lastSync: lastSync)
        let stats = StatsView(summary: summary, date: date, palette: palette, lastSync: lastSync)
        switch layout {
        case .extraLarge:
            GeometryReader { geo in
                let scale = min(geo.size.height / 2 / 152, geo.size.width / 132, 2)
                // 두 칸을 26×배율만큼 겹쳐 사이를 좁혀요 (위 칸은 로고가 없어 아래가 비어 있어서). 묶음은 가운데
                VStack(spacing: -26 * scale) {
                    stats.padding(RunPalette.widgetPadding * scale)
                        .environment(\.runShowsBrand, false)
                        .frame(height: geo.size.height / 2)
                    last.padding(RunPalette.widgetPadding * scale)
                        .frame(height: geo.size.height / 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.runScale, scale)
            }
        case .medium:
            HStack(spacing: 0) {
                stats.padding(RunPalette.widgetPadding)
                last.padding(RunPalette.widgetPadding)
            }
            .environment(\.runShowsBrand, false)
            .overlay(alignment: .bottom) {
                BrandMark(palette: palette).padding(.bottom, RunPalette.widgetPadding)
            }
        }
    }
}
