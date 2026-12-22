import WidgetKit
import SwiftUI

// MARK: - 잠금화면 위젯 (아이폰·아이패드·듀오 잠금화면, 애플 워치 없이)
// 잠금화면은 시스템이 단색(vibrant)으로 칠해요. 밝기 차이만 남겨 두면 읽기 좋게 색을 입혀요.

/// 누적: 사각형 = 이번 달 km + 작은 점 달력 (내용은 Shared/LockRects.swift)
struct StatsRectangularView: View {
    let entry: RunEntry
    var body: some View { LockStatsRect(summary: entry.summary, date: entry.date) }
}

/// 누적: 원형 = 이번 달 km (정수)
struct StatsCircularView: View {
    let entry: RunEntry
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text("\(Calendar.runCalendar.component(.month, from: entry.date))월")
                    .font(.system(size: 9, weight: .semibold).width(.expanded))
                Text(String(format: "%.0f", entry.summary.monthKm))
                    .font(.system(size: 18, weight: .bold).width(.expanded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                Text("km")
                    .font(.system(size: 9, weight: .semibold).width(.expanded))
            }
        }
    }
}

/// 누적: 한 줄 (시계 위)
struct StatsInlineView: View {
    let entry: RunEntry
    var body: some View {
        Label("\(Calendar.runCalendar.component(.month, from: entry.date))월 \(Format.km(entry.summary.monthKm))km",
              systemImage: "figure.run")
    }
}

/// 지난 러닝: 사각형 = 거리·페이스·시간 + 경로(없으면 트랙) (내용은 Shared/LockRects.swift)
struct LastRectangularView: View {
    let entry: RunEntry
    var body: some View { LockLastRect(run: entry.summary.lastRun, route: entry.lastRoute, date: entry.date) }
}

/// 지난 러닝: 원형 = 경로(없으면 트랙) 그림
struct LastCircularView: View {
    let entry: RunEntry
    var body: some View {
        // 배경 없이 경로(없으면 트랙) 선만
        LastRunShape(route: entry.lastRoute, lineWidth: 2)
            .padding(6)
    }
}

/// 지난 러닝: 한 줄
struct LastInlineView: View {
    let entry: RunEntry
    var body: some View {
        if let run = entry.summary.lastRun {
            Label("\(Format.runDay(run.end, now: entry.date)) \(Format.km(run.distanceKm))km", systemImage: "figure.run")
        } else {
            Label("러닝 기록 없음", systemImage: "figure.run")
        }
    }
}
