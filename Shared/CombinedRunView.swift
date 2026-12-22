import SwiftUI

/// 지난 러닝 + 누적을 한 칸에 (위젯의 중간·특대형과 앱 화면이 같이 써요)
/// - medium: 왼쪽 누적, 오른쪽 지난 러닝, 로고는 가운데 아래 하나
/// - extraLarge: 위 누적(로고 없음), 아래 지난 러닝. 맨 위 라벨·맨 아래 로고의 가장자리 여백은 큰 위젯과 같은 방식 (아이폰 342×554면 칸은 약 2.08배, 내용은 약 1.79배)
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
                // 큰 위젯과 같은 가장자리 여백: 맨 위 "12월"과 맨 아래 로고가 위젯 끝에서 10×배율만큼 떨어져요.
                // 한 칸 = 라벨 자리(11.6) + 내용(100) + 로고 자리(11.6), 두 칸 + 위아래 여백 10씩 = 266.4 → 배율 = 높이 / 266.4
                let layout = min(geo.size.height / 266.4, (geo.size.width - 50) / 112, 2.5)
                // 칸 나누기와 가장자리 여백은 layout 배율로, 글자·달력·별자리는 그보다 작게(0.86배) 그려요
                let scale = layout * 0.86
                let block = 123.2 * layout
                VStack(spacing: 0) {
                    stats.environment(\.runShowsBrand, false)
                        .frame(height: block)
                    last.frame(height: block)
                }
                .padding(.vertical, RunPalette.widgetPadding * layout)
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
