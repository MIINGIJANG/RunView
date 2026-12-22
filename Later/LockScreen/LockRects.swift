import SwiftUI

// MARK: - 잠금 화면 사각형 위젯 내용 (위젯과 앱 화면이 같이 써요)
// 위젯에선 시스템이 단색(vibrant)으로 칠해요. 앱 화면에선 라이트·다크에 맞춘 단색 팔레트로 그려요.

extension RunPalette {
    /// 앱 화면의 라이트 잠금 화면 흉내: 흰 바탕 위 검은 단색
    static let vibrantOnLight = RunPalette(
        primary: Color(red: 0.09, green: 0.09, blue: 0.10),
        secondary: Color.black.opacity(0.6),
        tertiary: Color.black.opacity(0.3),
        accent: Color(red: 0.09, green: 0.09, blue: 0.10),
        background: .clear,
        isLight: true
    )
}

/// 누적: 이번 달 km + 작은 점 달력, RunView 아래 가운데
struct LockStatsRect: View {
    let summary: RunSummary
    let date: Date
    var palette: RunPalette = .vibrant

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Calendar.runCalendar.component(.month, from: date))월")
                    .font(.system(size: 11, weight: .semibold).width(.expanded))
                    .foregroundStyle(palette.secondary)
                Text("\(Format.km(summary.monthKm))km")
                    .font(.system(size: 17, weight: .bold).width(.expanded))
                    .foregroundStyle(palette.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            MonthDots(date: date, runDays: summary.monthRunDays, palette: palette, cell: 8, dotSize: 5)
                .frame(width: 8 * 7)
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) { LockBrand(palette: palette) }
    }
}

/// 지난 러닝: 홈 화면 지난 러닝과 같은 모양 (왼쪽 거리·페이스·시간, 오른쪽 경로, 날짜 오른쪽 위)
struct LockLastRect: View {
    let run: RunRecord?
    let route: RunRoute?
    let date: Date
    var palette: RunPalette = .vibrant

    var body: some View {
        if let run {
            let pace = run.distanceKm > 0.05 ? run.duration / run.distanceKm : nil
            HStack(spacing: 6) {
                StatColumn(run: run, pace: pace, palette: palette)
                    .environment(\.runScale, 0.7)
                LastRunShape(route: route, lineWidth: 2, palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 10)
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                Text(Format.runDay(run.end, now: date))
                    .font(.system(size: 9, weight: .semibold).width(.expanded))
                    .foregroundStyle(palette.secondary)
                    .offset(y: -2)
            }
            .overlay(alignment: .bottom) { LockBrand(palette: palette) }
        } else {
            Label("최근 60일 러닝 없음", systemImage: "figure.run")
                .font(.system(size: 12, weight: .semibold).width(.expanded))
                .foregroundStyle(palette.primary)
        }
    }
}

private struct LockBrand: View {
    let palette: RunPalette
    var body: some View {
        Text("RunView")
            .font(.system(size: 9, weight: .bold).width(.expanded))
            .foregroundStyle(palette.secondary)
            .offset(y: 2)
    }
}

/// 경로가 있으면 경로, 없거나 실내 러닝이면 트랙 (같은 그라데이션)
struct LastRunShape: View {
    let route: RunRoute?
    var lineWidth: CGFloat = 2
    var palette: RunPalette = .vibrant
    var body: some View {
        if let route, route.points.count >= 2 {
            ConstellationRoute(points: route.points, palette: palette, lineWidth: lineWidth)
        } else {
            TrackView(palette: palette, lineWidth: lineWidth)
        }
    }
}
