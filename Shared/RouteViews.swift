import SwiftUI
import UIKit

// MARK: - 경로 모양

/// 경로 선. .trim(from:to:)으로 "그려지는" 애니메이션을 만들어요.
struct RouteShape: Shape {
    var points: [RoutePoint]

    func path(in rect: CGRect) -> Path {
        // 화면 좌표로 맞춘 뒤 잔떨림을 지우고, 꺾이는 곳을 같은 R로 둥글려요
        let pts = RouteMath.clean(RouteMath.fit(points, in: rect), in: rect)
        return RouteMath.roundedPath(pts, in: rect)
    }
}

/// 경로를 따라 움직이는 점 (progress 0~1)
struct RouteHeadShape: Shape {
    var points: [RoutePoint]
    var progress: CGFloat
    var radius: CGFloat = 5

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let pts = RouteMath.fit(points, in: rect)
        guard pts.count >= 2, let head = RouteMath.partial(pts, fraction: progress).last else { return Path() }
        return Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2))
    }
}

// MARK: - 위젯용: 지난 러닝 경로 (크게)

/// 위젯은 계속 도는 애니메이션을 못 써요(Apple 문서: 데이터가 바뀔 때만, 최대 2초).
/// 새 러닝이 들어와 위젯이 바뀌면 .id + .transition으로 경로가 커지면서 나타나요.
struct LastRunRoute: View {
    let route: RunRoute
    let palette: RunPalette
    var lineWidth: CGFloat = 3
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        // 바깥 ZStack은 그대로 있고 안쪽만 러닝이 바뀔 때 새로 들어와서, 들어오는 전환이 애니메이션돼요
        ZStack {
            ZStack {
                // 별자리처럼: 꺾이는 곳을 별(원)로, 별 사이를 가는 직선으로. 출발은 흐리게 → 도착은 밝게
                ConstellationRoute(points: route.points, palette: palette, lineWidth: lineWidth)
            }
            .id(route.runID)
            .transition(.scale(scale: 0.7).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(dimmed ? nil : .easeOut(duration: 1.6), value: route.runID)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 별자리 경로 (위젯)

/// 경로를 꺾이는 곳 몇 개(최대 12개)로 줄여 별(원)로 찍고, 별 사이를 가는 직선으로 이어요.
/// 선은 별에 닿지 않게 양 끝을 조금 비워요. 출발 별은 흐리게, 도착 별은 가장 밝고 조금 크게.
struct ConstellationRoute: View {
    let points: [RoutePoint]
    let palette: RunPalette
    /// 기준 굵기 (별 반지름 = 0.65배, 선 굵기 = 0.28배)
    var lineWidth: CGFloat = 3
    @Environment(\.self) private var environment
    /// 별 자리 계산 결과를 크기별로 기억해요. 그려지는 애니메이션은 매 프레임 다시 그리는데, 그때마다 다시 계산하지 않게
    @State private var cache = StarCache()

    var body: some View {
        let accent = palette.accent.resolve(in: environment)
        let light = palette.isLight
        // 앱에서만 별이 출발부터 하나씩 켜지고 선이 이어져요 (미리보기와 같은 순서·시간). 위젯은 바로 다 그려진 모습
        DrawClock(duration: 2.2) { t in
        Canvas { ctx, size in
            let r = lineWidth * 0.65, m = r * 1.4
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: m, dy: m)
            let gap = r + 1.3
            let stars = cache.stars(points: points, size: size) {
                Self.stars(RouteMath.fit(points, in: rect), in: rect, minGap: gap * 2.6)
            }
            let n = stars.count
            guard n > 0 else { return }
            func k(_ i: Int) -> Float { 0.35 + 0.65 * (n > 1 ? Float(i) / Float(n - 1) : 1) }
            let step = 1.6 / Double(max(n, 1))
            // 흐린 쪽은 바탕 쪽으로 섞어요: 다크는 검정 쪽, 라이트는 흰색 쪽 (GradientRoute와 같아요)
            func color(_ k: Float) -> Color {
                func mix(_ c: Float) -> Float { light ? 1 - (1 - c) * k : c * k }
                return Color(Color.Resolved(red: mix(accent.red), green: mix(accent.green), blue: mix(accent.blue), opacity: 1))
            }
            for i in stride(from: 1, to: n, by: 1) {
                let a = stars[i - 1], b = stars[i]
                let d = hypot(b.x - a.x, b.y - a.y)
                guard d > gap * 2 else { continue }
                let ux = (b.x - a.x) / d, uy = (b.y - a.y) / d
                var p = Path()
                p.move(to: CGPoint(x: a.x + ux * gap, y: a.y + uy * gap))
                p.addLine(to: CGPoint(x: b.x - ux * gap, y: b.y - uy * gap))
                let drawn = DrawEase.lineIn(t, delay: step * Double(i - 1) + 0.12)
                guard drawn > 0 else { continue }
                if drawn < 1 { p = p.trimmedPath(from: 0, to: drawn) }
                ctx.stroke(p, with: .color(color((k(i - 1) + k(i)) / 2 * 0.8)),
                           style: StrokeStyle(lineWidth: lineWidth * 0.28, lineCap: .round))
            }
            for (i, c) in stars.enumerated() {
                let (sc, op) = DrawEase.starIn(t, delay: step * Double(i))
                guard op > 0 else { continue }
                let rr = (i == n - 1 ? r * 1.35 : r) * sc
                ctx.opacity = op
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                         with: .color(color(k(i))))
            }
        }
        }
        .widgetAccentable()
    }

    /// 별 자리: 긴 변의 12%(선이 보일 만큼은 최소)보다 가까운 점은 하나로, 그다음 RDP(허용 오차 4%)로 큰 꺾임만. 최대 12개
    static func stars(_ pts: [CGPoint], in rect: CGRect, minGap: CGFloat = 0) -> [CGPoint] {
        let side = Float(max(rect.width, rect.height))
        let p = RouteMath.dropClose(pts.map { RoutePoint(x: Float($0.x), y: Float($0.y)) },
                                    minDistance: max(side * 0.12, Float(minGap)))
        // 허용 오차 4%로 큰 꺾임만 남기고, 그래도 12개가 넘으면 가장 중요한 12개 (RDP를 한 번만 돌려요)
        return RouteMath.simplify(p, maxCount: 12, minTolerance: side * 0.04)
            .map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }
    }
}

/// ConstellationRoute의 별 자리 캐시 (같은 경로·같은 크기면 다시 계산하지 않아요)
final class StarCache {
    private var key: (count: Int, first: RoutePoint?, last: RoutePoint?, size: CGSize)?
    private var value: [CGPoint] = []

    func stars(points: [RoutePoint], size: CGSize, compute: () -> [CGPoint]) -> [CGPoint] {
        if let k = key, k.count == points.count, k.first == points.first, k.last == points.last, k.size == size {
            return value
        }
        value = compute()
        key = (points.count, points.first, points.last, size)
        return value
    }
}

// MARK: - 진행 방향 그라데이션 (위젯·앱 공용)

/// 출발점은 흐리게(25%), 도착점으로 갈수록 진하게(100%) 칠해요.
struct GradientRoute: View {
    let points: [RoutePoint]
    let palette: RunPalette
    var lineWidth: CGFloat = 3
    /// 트랙처럼 이미 매끈한 모양은 잔떨림 지우기를 건너뛰어요 (곡선이 각지지 않게)
    var smooth = true
    /// 트랙처럼 비스듬히 내려다본 모양은 가까운 쪽(아래)을 굵게, 먼 쪽(위)을 가늘게 칠해 깊이감을 줘요
    var depth = false
    /// 처음·끝 절단면 방향 (미터 좌표, 위가 +y). 없으면 선에 수직으로 잘라요
    var cuts: (start: CGVector, end: CGVector)? = nil
    @Environment(\.self) private var environment

    var body: some View {
        // 촘촘한 짧은 선을 하나씩 칠해요. 반투명을 겹치면 이음매가 보여서,
        // 색을 검은 배경에 미리 섞은 불투명 색으로 칠해요 (스탠바이 배경은 검정)
        let accent = palette.accent.resolve(in: environment)
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let fitted = RouteMath.fit(points, in: rect)
            let pts = smooth ? RouteMath.clean(fitted, in: rect) : fitted
            // 미터 좌표(위 +y)를 화면 방향(아래 +y)으로: fit은 가로세로 같은 배율이라 y만 뒤집으면 돼요
            let screenCuts = cuts.map { (CGVector(dx: $0.start.dx, dy: -$0.start.dy), CGVector(dx: $0.end.dx, dy: -$0.end.dy)) }
            Self.strokeGradient(pts, in: rect, context: &ctx, accent: accent, lineWidth: lineWidth, depth: depth, cuts: screenCuts,
                                towardWhite: palette.isLight)
        }
        .widgetAccentable()
    }
}

extension GradientRoute {
    /// 출발 25% → 도착 100% 진하기로 칠해요. 촘촘한 짧은 선을 검은 배경에 미리 섞은 불투명 색으로 칠해서 이음매가 안 보여요
    static func strokeGradient(_ pts: [CGPoint], in rect: CGRect, context ctx: inout GraphicsContext,
                               accent: Color.Resolved, lineWidth: CGFloat, depth: Bool = false,
                               cuts: (CGVector, CGVector)? = nil, towardWhite: Bool = false) {
        let dense = RouteMath.densePoints(pts, in: rect, step: max(1, lineWidth * 0.6))
        guard dense.count >= 2 else { return }
        let s0 = dense[0], s1 = dense[1], e0 = dense[dense.count - 1], e1 = dense[dense.count - 2]
        let uS = unit(CGVector(dx: s0.x - s1.x, dy: s0.y - s1.y)), uE = unit(CGVector(dx: e0.x - e1.x, dy: e0.y - e1.y))
        // 처음·끝 모서리를 각지게: 이음매는 모두 둥글게(round) 칠하고,
        // 처음·끝 점 바깥으로 튀어나오는 둥근 부분만 작은 사각형으로 잘라 내요
        // depth: 화면 아래(가까운 쪽)일수록 굵게. 먼 쪽 0.6배 ~ 가까운 쪽 1.2배
        let ys = dense.map(\.y), y0 = ys.min() ?? 0, yh = max((ys.max() ?? 0) - y0, 0.001)
        func width(_ y: CGFloat) -> CGFloat { depth ? lineWidth * (0.6 + 0.6 * (y - y0) / yh) : lineWidth }
        var g = ctx
        let wS = width(s0.y), wE = width(e0.y)
        // 절단면: 지정이 없으면 선에 수직
        let cS = cuts.map { unit($0.0) } ?? CGVector(dx: -uS.dy, dy: uS.dx)
        let cE = cuts.map { unit($0.1) } ?? CGVector(dx: -uE.dy, dy: uE.dx)
        var caps = Path()
        // 자르는 칸은 끝 부분만 겨우 덮을 만큼 작게 (크면 근처를 지나는 다른 구간까지 잘려 나가요).
        // 수직 절단은 굵기만큼, 비스듬한 절단은 늘려 칠한 부분까지 덮게 조금 더
        let k: CGFloat = cuts == nil ? 1 : 1.6
        caps.addPath(cutBox(at: s0, out: uS, cut: cS, size: wS * k))
        caps.addPath(cutBox(at: e0, out: uE, cut: cE, size: wE * k))
        g.clip(to: caps, options: .inverse)
        // 비스듬한 절단면은 한쪽 모서리가 끝 점보다 앞에 있어서, 선을 굵기만큼 더 늘려 칠한 뒤 잘라요 (모서리가 뾰족하게)
        // 흐린 시작은 바탕 쪽으로 섞어요: 다크는 검정 쪽(accent × k), 라이트는 흰색 쪽(1 − (1 − accent) × k)
        func color(_ k: Float) -> Color {
            func mix(_ c: Float) -> Float { towardWhite ? 1 - (1 - c) * k : c * k }
            return Color(Color.Resolved(red: mix(accent.red), green: mix(accent.green), blue: mix(accent.blue), opacity: 1))
        }
        if cuts != nil {
            for (e, u, w, k) in [(s0, uS, wS, Float(0.25)), (e0, uE, wE, Float(1))] {
                var p = Path()
                p.move(to: e)
                p.addLine(to: CGPoint(x: e.x + u.dx * w, y: e.y + u.dy * w))
                g.stroke(p, with: .color(color(k)), style: StrokeStyle(lineWidth: w, lineCap: .round))
            }
        }
        let total = max(RouteMath.length(dense), 0.001)
        var walked: CGFloat = 0
        for i in 1..<dense.count {
            let a = dense[i - 1], b = dense[i]
            let seg = hypot(b.x - a.x, b.y - a.y)
            let k = Float(0.25 + 0.75 * (walked + seg / 2) / total)
            walked += seg
            var p = Path()
            p.move(to: a)
            p.addLine(to: b)
            g.stroke(p, with: .color(color(k)), style: StrokeStyle(lineWidth: width((a.y + b.y) / 2), lineCap: .round))
        }
    }

    static func unit(_ v: CGVector) -> CGVector {
        let l = max(hypot(v.dx, v.dy), 0.0001)
        return CGVector(dx: v.dx / l, dy: v.dy / l)
    }

    /// 끝 점 e에서 절단선(cut 방향) 바깥쪽(out 방향)을 덮는 평행사변형. 여기를 잘라 내면 끝이 절단선을 따라 반듯해요
    static func cutBox(at e: CGPoint, out u: CGVector, cut c: CGVector, size L: CGFloat) -> Path {
        var p = Path()
        p.addLines([CGPoint(x: e.x + c.dx * L, y: e.y + c.dy * L),
                    CGPoint(x: e.x + c.dx * L + u.dx * L, y: e.y + c.dy * L + u.dy * L),
                    CGPoint(x: e.x - c.dx * L + u.dx * L, y: e.y - c.dy * L + u.dy * L),
                    CGPoint(x: e.x - c.dx * L, y: e.y - c.dy * L)])
        p.closeSubpath()
        return p
    }
}

// MARK: - 경로가 없을 때: 트랙 한 바퀴

/// 경로와 똑같이 선 하나만 그려요 (레인·출발선 같은 배경 없이). 400m 트랙 1레인을 비스듬히 내려다본 모양으로, 같은 그라데이션으로 한 바퀴
struct TrackView: View {
    let palette: RunPalette
    var lineWidth: CGFloat = 3
    @Environment(\.runScale) private var scale

    var body: some View {
        GradientRoute(points: RouteMath.track, palette: palette, lineWidth: lineWidth, smooth: false, depth: true, cuts: RouteMath.trackCuts)
            .frame(maxWidth: 64 * scale, maxHeight: 44 * scale)   // 비스듬한 트랙은 가로로 넓적해요
    }
}

// MARK: - 경로가 없을 때: 흩뿌린 별 다섯 개

/// 경로가 없는 러닝: 크기가 모두 다른 네 갈래 별 다섯 개를 흩뿌리고 선은 잇지 않아요.
/// 경로 데이터가 없어 기록을 별자리로 잇지 못했다는 느낌. 위치·크기는 늘 같아요 (칸 폭 기준 비율)
struct LoneStar: View {
    let palette: RunPalette
    var lineWidth: CGFloat = 3

    /// (x, y: 높이 비율, 바깥 반지름: 폭 비율)
    static let stars: [(CGFloat, CGFloat, CGFloat)] = [(0.38, 0.30, 0.26), (0.75, 0.62, 0.17), (0.25, 0.75, 0.12), (0.80, 0.18, 0.09), (0.52, 0.92, 0.06)]

    @Environment(\.self) private var environment

    var body: some View {
        // 별마다 단색이고, 진하기는 경로 별자리와 같은 단계(0.35 ~ 1)로: 가장 큰 별이 가장 진하고 작을수록 흐리게
        let accent = palette.accent.resolve(in: environment)
        let light = palette.isLight
        // 앱에서만 큰 별부터 0.22초 간격으로 하나씩 반짝 켜져요 (미리보기와 같아요)
        DrawClock(duration: 1.6) { t in
        Canvas { ctx, size in
            let w = size.width, h = size.height, n = Self.stars.count
            func color(_ k: Float) -> Color {
                func mix(_ c: Float) -> Float { light ? 1 - (1 - c) * k : c * k }
                return Color(Color.Resolved(red: mix(accent.red), green: mix(accent.green), blue: mix(accent.blue), opacity: 1))
            }
            for (i, (x, y, r)) in Self.stars.enumerated() {
                let (sc, op) = DrawEase.starIn(t, delay: 0.22 * Double(i))
                guard op > 0 else { continue }
                let c = CGPoint(x: x * w, y: y * h), D = r * w / 0.42 * sc
                ctx.opacity = op
                ctx.fill(SparkleShape().path(in: CGRect(x: c.x - D / 2, y: c.y - D / 2, width: D, height: D)),
                         with: .color(color(Float(1 - 0.65 * CGFloat(i) / CGFloat(n - 1)))))
            }
        }
        }
        .frame(width: 44 * lineWidth / 3, height: 60 * lineWidth / 3)
        .widgetAccentable()
        .accessibilityLabel("경로 없는 러닝")
    }
}

extension Color {
    /// 흰색(1)이나 검정(0) 쪽으로 t만큼 섞은 색 (iOS 17에서도 쓰려고 직접 계산해요. Color.mix는 iOS 18부터)
    func blended(toward v: CGFloat, _ t: CGFloat) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(red: r + (v - r) * t, green: g + (v - g) * t, blue: b + (v - b) * t, opacity: a)
    }
}

/// 네 갈래 별: 칸의 42%까지 뻗고, 끝과 끝은 가운데에서 12% 떨어진 점을 향해 휘어요
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY), R = min(rect.width, rect.height) * 0.42, k = R * 0.12
        let tips = [CGPoint(x: c.x, y: c.y - R), CGPoint(x: c.x + R, y: c.y), CGPoint(x: c.x, y: c.y + R), CGPoint(x: c.x - R, y: c.y)]
        let ctls = [CGPoint(x: c.x + k, y: c.y - k), CGPoint(x: c.x + k, y: c.y + k), CGPoint(x: c.x - k, y: c.y + k), CGPoint(x: c.x - k, y: c.y - k)]
        var p = Path()
        p.move(to: tips[0])
        for i in 0..<4 { p.addQuadCurve(to: tips[(i + 1) % 4], control: ctls[i]) }
        p.closeSubpath()
        return p
    }
}

// MARK: - 앱용: 경로가 그려지는 모션 그래픽 (계속 반복)

struct RouteAnimationView: View {
    let route: RunRoute
    var palette: RunPalette = .day
    var duration: Double = 2.6
    /// 다 그린 뒤 멈춰 있는 시간
    var pause: Double = 0.9

    @State private var progress: CGFloat = 0
    @State private var restart = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // 전체 코스 (흐리게)
            RouteShape(points: route.points)
                .stroke(palette.tertiary.opacity(0.35),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            // 그려지는 선: 진행 방향 그라데이션을 지금까지 그린 만큼만 보여 줘요
            GradientRoute(points: route.points, palette: palette, lineWidth: 6)
                .mask(
                    RouteShape(points: route.points)
                        .trim(from: 0, to: progress)
                        .stroke(style: StrokeStyle(lineWidth: 28, lineCap: .round, lineJoin: .round))
                )
        }
        .padding(18)
        .aspectRatio(1, contentMode: .fit)
        .contentShape(Rectangle())
        .onTapGesture { restart += 1 }
        // 경로가 바뀌거나 탭하면 반복을 처음부터 다시 시작해요. 화면에서 사라지면 자동으로 멈춰요.
        .task(id: "\(route.runID)-\(restart)-\(reduceMotion)") { await loop() }
        .accessibilityElement()
        .accessibilityLabel("오늘 러닝 경로")
        .accessibilityHint("두 번 탭하면 처음부터 다시 그려요")
        .accessibilityAddTraits(.isButton)
    }

    @MainActor
    private func loop() async {
        guard !reduceMotion else { progress = 1; return }   // 동작 줄이기: 완성된 경로만
        while !Task.isCancelled {
            progress = 0
            // 0으로 되돌린 화면이 한 번 그려진 뒤에 애니메이션을 시작해야 처음부터 그려져요
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: duration)) { progress = 1 }
            try? await Task.sleep(for: .seconds(duration + pause))
        }
    }
}


// MARK: - 앱에서만 그림이 그려지는 애니메이션

private struct AnimateDrawingsKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// true면 별자리·경로 그림이 나타날 때 한 번 그려지는 애니메이션을 해요. 앱 화면에서만 켜요 (위젯은 기본값 false)
    var animateDrawings: Bool {
        get { self[AnimateDrawingsKey.self] }
        set { self[AnimateDrawingsKey.self] = newValue }
    }
}

/// 그림이 나타난 뒤 지난 시간(초)을 넘겨줘요. 위젯이거나, 동작 줄이기를 켰거나, 다 그려진 뒤에는 nil(완성된 모습)
struct DrawClock<Content: View>: View {
    let duration: Double
    @ViewBuilder let content: (Double?) -> Content
    @Environment(\.animateDrawings) private var animate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false

    var body: some View {
        if animate && !reduceMotion {
            TimelineView(.animation(minimumInterval: nil, paused: finished)) { timeline in
                content(finished ? nil : max(0, timeline.date.timeIntervalSince(start)))
            }
            .onAppear { start = .now; finished = false }
            .task(id: start) {
                try? await Task.sleep(for: .seconds(duration))
                finished = true
            }
        } else {
            content(nil)
        }
    }
}


/// 그려지는 속도 곡선 (미리보기 CSS 애니메이션과 같아요)
enum DrawEase {
    /// 별이 0에서 커지며 살짝 튀었다 자리 잡아요 (0.45초, 미리보기 starIn과 같아요). (크기 배율, 불투명도)
    static func starIn(_ t: Double?, delay: Double) -> (CGFloat, Double) {
        guard let t else { return (1, 1) }
        let p = min(max((t - delay) / 0.45, 0), 1)
        guard p > 0 else { return (0, 0) }
        let s = 1.70158, q = p - 1
        return (CGFloat(1 + (s + 1) * q * q * q + s * q * q), min(1, p / 0.6))
    }

    /// 선이 앞 별에서 다음 별 쪽으로 그어져요 (0.35초, 처음 빠르고 끝에서 느리게). 그려진 비율 0~1
    static func lineIn(_ t: Double?, delay: Double) -> CGFloat {
        guard let t else { return 1 }
        let p = min(max((t - delay) / 0.35, 0), 1)
        return CGFloat(1 - (1 - p) * (1 - p))
    }
}

extension Animation {
    /// 빠르게 시작해 길고 부드럽게 끝나는 기본 곡선 cubic-bezier(0.22, 1, 0.36, 1) (미리보기 페이지와 같아요)
    static func smoothOut(_ duration: Double) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }
}
