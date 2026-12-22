import SwiftUI   // Path(roundedPath 반환 타입)가 SwiftUI 타입이라 필요해요
import CoreGraphics

// MARK: - 러닝 경로 (위젯용으로 줄인 GPS 좌표)

/// 출발점 기준 미터 좌표 (x = 동쪽, y = 북쪽). 위경도 대신 이걸 저장해서 크기를 줄여요.
struct RoutePoint: Codable, Hashable {
    let x: Float
    let y: Float
}

/// 운동 하나의 경로. runID는 RunRecord.id(= HKWorkout.uuid)와 같아요.
struct RunRoute: Codable, Hashable {
    let runID: UUID
    let end: Date
    let points: [RoutePoint]

    /// 기록 하나의 경로 (실내 러닝이면 nil)
    static func find(for run: RunRecord?, in routes: [RunRoute]) -> RunRoute? {
        guard let run else { return nil }
        return routes.first { $0.runID == run.id && $0.points.count >= 2 }
    }

    /// 오늘 뛴 기록 중 경로가 있는 가장 최근 것 (실내 러닝은 경로가 없어서 건너뜀)
    static func latest(for today: RunSummary.TodayRun?, in routes: [RunRoute]) -> RunRoute? {
        guard let today else { return nil }
        let byID = Dictionary(routes.map { ($0.runID, $0) }, uniquingKeysWith: { a, _ in a })
        for id in today.runIDs.reversed() {
            if let r = byID[id], r.points.count >= 2 { return r }
        }
        return nil
    }
}

enum RouteMath {
    /// 위젯·App Group에 저장할 최대 점 개수
    static let maxPoints = 120

    struct LatLon: Hashable {
        let lat: Double
        let lon: Double
    }

    /// GPS 좌표 → 출발점 기준 미터 (몇 km 범위에선 평면 근사로 충분해요)
    static func project(_ coords: [LatLon]) -> [RoutePoint] {
        guard let origin = coords.first else { return [] }
        let k = cos(origin.lat * .pi / 180)
        return coords.map {
            RoutePoint(x: Float(($0.lon - origin.lon) * 111_320 * k),
                       y: Float(($0.lat - origin.lat) * 110_574))
        }
    }

    /// GPS 좌표를 줄여서 저장용 점으로: 투영 → 멈춰 있을 때 흔들린 점 제거 → 모양 유지하며 단순화 → 최대 개수 맞춤
    /// (예전엔 허용 오차를 1.5배씩 키우며 RDP를 여러 번 다시 돌렸는데, 이제 2m로 한 번 줄인 뒤
    /// 점마다 중요도를 한 번만 계산해 가장 중요한 maxPoints개를 골라요)
    static func reduce(_ coords: [LatLon], maxPoints: Int = maxPoints) -> [RoutePoint] {
        let points = dropClose(project(coords), minDistance: 2)
        guard points.count > 2 else { return points }
        return simplify(simplify(points, tolerance: 2), maxCount: maxPoints)
    }

    /// 바로 앞 점과 minDistance(m)보다 가까운 점은 버려요. 마지막 점은 항상 남겨요.
    static func dropClose(_ points: [RoutePoint], minDistance: Float) -> [RoutePoint] {
        guard var last = points.first else { return [] }
        var out = [last]
        for (i, p) in points.enumerated().dropFirst() {
            let isLast = i == points.count - 1
            if dist(p, last) >= minDistance {
                out.append(p)
                last = p
            } else if isLast, out.count > 1 {
                out[out.count - 1] = p
            } else if isLast {
                out.append(p)
            }
        }
        return out
    }

    /// Ramer–Douglas–Peucker 단순화 (재귀 대신 스택, 점이 수천 개여도 안전)
    static func simplify(_ p: [RoutePoint], tolerance: Float) -> [RoutePoint] {
        guard p.count > 2 else { return p }
        var keep = [Bool](repeating: false, count: p.count)
        keep[0] = true
        keep[p.count - 1] = true
        var stack: [(Int, Int)] = [(0, p.count - 1)]
        while let segment = stack.popLast() {
            let (s, e) = segment
            guard e > s + 1 else { continue }
            var maxD: Float = -1
            var index = s
            for i in (s + 1)..<e {
                let d = distanceToSegment(p[i], p[s], p[e])
                if d > maxD { maxD = d; index = i }
            }
            if maxD > tolerance {
                keep[index] = true
                stack.append((s, index))
                stack.append((index, e))
            }
        }
        var out: [RoutePoint] = []
        out.reserveCapacity(p.count / 4)
        for i in p.indices where keep[i] { out.append(p[i]) }
        return out
    }

    /// RDP 중요도: 점마다 "허용 오차가 이 값보다 작으면 살아남는다"는 값을 한 번에 구해요 (양 끝은 무한대).
    /// simplify(p, tolerance: t)는 중요도 > t 인 점들과 정확히 같아요. 자식 구간의 값은 부모 값을 넘지 않게 잘라서
    /// 큰 값부터 고르면 늘 올바른 RDP 결과가 돼요.
    static func importance(_ p: [RoutePoint]) -> [Float] {
        var imp = [Float](repeating: 0, count: p.count)
        guard !p.isEmpty else { return imp }
        imp[0] = .infinity
        imp[p.count - 1] = .infinity
        guard p.count > 2 else { return imp }
        var stack: [(s: Int, e: Int, cap: Float)] = [(0, p.count - 1, .infinity)]
        stack.reserveCapacity(64)
        while let (s, e, cap) = stack.popLast() {
            guard e > s + 1 else { continue }
            var maxD: Float = -1
            var index = s
            for i in (s + 1)..<e {
                let d = distanceToSegment(p[i], p[s], p[e])
                if d > maxD { maxD = d; index = i }
            }
            let v = min(maxD, cap)
            imp[index] = v
            stack.append((s, index, v))
            stack.append((index, e, v))
        }
        return imp
    }

    /// 모양을 가장 잘 지키는 점을 최대 maxCount개만 (minTolerance 이하로 덜 중요한 점은 개수와 상관없이 버려요)
    static func simplify(_ p: [RoutePoint], maxCount: Int, minTolerance: Float = 0) -> [RoutePoint] {
        guard p.count > 2, maxCount >= 2 else { return Array(p.prefix(max(maxCount, 0))) }
        let imp = importance(p)
        var kept = p.indices.filter { imp[$0] > minTolerance }
        if kept.count > maxCount {
            kept = Array(kept.sorted { imp[$0] > imp[$1] }.prefix(maxCount)).sorted()
        }
        return kept.map { p[$0] }
    }

    static func uniformSample(_ p: [RoutePoint], count: Int) -> [RoutePoint] {
        guard p.count > count, count >= 2 else { return p }
        let step = Double(p.count - 1) / Double(count - 1)
        return (0..<count).map { p[Int((Double($0) * step).rounded())] }
    }

    // MARK: 화면에 그리기

    /// 경로를 rect 안에 비율 유지하며 가운데 맞춤 (북쪽이 위)
    static func fit(_ points: [RoutePoint], in rect: CGRect) -> [CGPoint] {
        guard let first = points.first else { return [] }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        let w = CGFloat(maxX - minX), h = CGFloat(maxY - minY)
        let scale: CGFloat
        switch (w > 0, h > 0) {
        case (true, true): scale = min(rect.width / w, rect.height / h)
        case (true, false): scale = rect.width / w
        case (false, true): scale = rect.height / h
        case (false, false): scale = 0
        }
        let cx = CGFloat(minX + maxX) / 2, cy = CGFloat(minY + maxY) / 2
        return points.map {
            CGPoint(x: rect.midX + (CGFloat($0.x) - cx) * scale,
                    y: rect.midY - (CGFloat($0.y) - cy) * scale)
        }
    }

    // MARK: 그리기 전 후처리 (화면 크기에 비례해서, 위젯과 앱이 같은 모양)

    /// GPS 잔떨림(울퉁불퉁)을 지워요: 너무 가까운 점을 버리고 RDP로 한 번 더 펴요.
    /// tolerance는 그림 칸의 긴 변 × 1.5%
    static func clean(_ pts: [CGPoint], in rect: CGRect) -> [CGPoint] {
        let tol = Float(max(rect.width, rect.height) * 0.015)
        let p = pts.map { RoutePoint(x: Float($0.x), y: Float($0.y)) }
        return simplify(dropClose(p, minDistance: tol * 1.5), tolerance: tol)
            .map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }
    }

    /// 모든 꺾이는 곳을 같은 반지름(R)으로 살짝 둥글린 선. R은 그림 칸의 긴 변 × 2%,
    /// 양옆 선분이 짧으면 그 절반까지만
    static func roundedPath(_ pts: [CGPoint], in rect: CGRect) -> Path {
        var path = Path()
        guard let first = pts.first, pts.count >= 2 else { return path }
        let radius = max(rect.width, rect.height) * 0.02
        path.move(to: first)
        if pts.count > 2 {
            for i in 1..<(pts.count - 1) {
                let a = pts[i - 1], c = pts[i], b = pts[i + 1]
                let l1 = hypot(c.x - a.x, c.y - a.y), l2 = hypot(b.x - c.x, b.y - c.y)
                guard l1 > 0, l2 > 0 else { continue }
                let r = min(radius, l1 / 2, l2 / 2)
                path.addLine(to: CGPoint(x: c.x - (c.x - a.x) / l1 * r, y: c.y - (c.y - a.y) / l1 * r))
                path.addQuadCurve(to: CGPoint(x: c.x + (b.x - c.x) / l2 * r, y: c.y + (b.y - c.y) / l2 * r),
                                  control: c)
            }
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }

    /// roundedPath와 같은 선을 step 간격의 촘촘한 점으로 바꿔요 (그라데이션을 이음매 없이 칠하려고)
    static func densePoints(_ pts: [CGPoint], in rect: CGRect, step: CGFloat) -> [CGPoint] {
        guard pts.count >= 2 else { return pts }
        let radius = max(rect.width, rect.height) * 0.02
        var out: [CGPoint] = [pts[0]]
        func line(to b: CGPoint) {
            let a = out[out.count - 1]
            let n = max(1, Int((hypot(b.x - a.x, b.y - a.y) / step).rounded(.up)))
            for i in 1...n {
                let t = CGFloat(i) / CGFloat(n)
                out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        for i in 1..<(pts.count - 1) {
            let a = pts[i - 1], c = pts[i], b = pts[i + 1]
            let l1 = hypot(c.x - a.x, c.y - a.y), l2 = hypot(b.x - c.x, b.y - c.y)
            guard l1 > 0, l2 > 0 else { line(to: c); continue }
            let r = min(radius, l1 / 2, l2 / 2)
            let p1 = CGPoint(x: c.x - (c.x - a.x) / l1 * r, y: c.y - (c.y - a.y) / l1 * r)
            let p2 = CGPoint(x: c.x + (b.x - c.x) / l2 * r, y: c.y + (b.y - c.y) / l2 * r)
            line(to: p1)
            for k in 1...6 {   // 꺾임 곡선 (2차 베지어)
                let t = CGFloat(k) / 6, u = 1 - t
                out.append(CGPoint(x: u * u * p1.x + 2 * u * t * c.x + t * t * p2.x,
                                   y: u * u * p1.y + 2 * u * t * c.y + t * t * p2.y))
            }
        }
        line(to: pts[pts.count - 1])
        return out
    }

    /// 경로가 없는 러닝(실내, 다른 앱 기록)에 대신 그리는 400m 트랙 (미터, 위가 +y).
    /// 직선 84.39m, 1레인 곡선 반지름 36.5m. offset만큼 바깥 레인.
    /// 관중석에서 비스듬히 내려다본 모양: 땅 위 트랙을 45° 돌리고, 위아래를 절반으로 눌러요. 먼 쪽은 조금 작게(원근).
    /// 앞 직선 왼쪽에서 출발해 시계 반대 방향으로 거의 한 바퀴
    static func trackLane(offset: Float = 0) -> [RoutePoint] {
        let r: Float = 36.5 + offset, half: Float = 84.39 / 2, n = 32
        var g: [(Float, Float)] = []   // 땅 위 좌표 (x: 직선 방향, z: 관중석에서 먼 쪽이 +)
        for i in 0...8 { g.append((-half + Float(i) / 8 * 2 * half, -r)) }                                   // 앞 직선 →
        for i in 1...n { let a = -.pi / 2 + Float(i) / Float(n) * .pi; g.append((half + r * cos(a), r * sin(a))) }  // 오른쪽 곡선
        for i in 1...8 { g.append((half - Float(i) / 8 * 2 * half, r)) }                                     // 뒤 직선 ←
        // 왼쪽 곡선은 출발점 약 65m 앞에서 멈춰서, 처음과 끝 사이에 눈에 띄는 간격을 둬요.
        // 한 바퀴를 다 이으면 가장 흐린 시작과 가장 진한 끝이 맞닿아 그라데이션이 툭 끊겨 보여서요
        for i in 1...(n - trackStopShort) { let a = .pi / 2 + Float(i) / Float(n) * .pi; g.append((-half + r * cos(a), r * sin(a))) }
        return g.map { trackProject($0.0, $0.1) }
    }
    static let trackStopShort = 18

    /// 땅 위 점을 비스듬히 내려다본 화면 좌표로: 45° 돌리고, 위아래 0.5배, 먼 쪽은 조금 작게(원근)
    static func trackProject(_ x: Float, _ z: Float) -> RoutePoint {
        let yaw: Float = -45 * .pi / 180, c = cos(yaw), s = sin(yaw)
        let X = x * c - z * s, Z = x * s + z * c, q = 1 / (1 + Z * 0.003)
        return RoutePoint(x: X * q, y: Z * 0.5 * q)
    }

    /// 트랙 처음·끝 절단면 방향 (미터 좌표, 위가 +y). 땅 위에서 레인을 가로지르는 선(곡선 중심에서 바깥 방향)을
    /// 같은 각도로 내려다본 방향이라, 끝이 화면에 수직이 아니라 트랙 바닥에 붙은 것처럼 비스듬히 잘려요
    static let trackCuts: (start: CGVector, end: CGVector) = {
        let r: Float = 36.5, half: Float = 84.39 / 2, n = 32
        func dir(_ x: Float, _ z: Float, _ dx: Float, _ dz: Float) -> CGVector {
            let a = trackProject(x - dx, z - dz), b = trackProject(x + dx, z + dz)
            return CGVector(dx: CGFloat(b.x - a.x), dy: CGFloat(b.y - a.y))
        }
        let ae = Float.pi / 2 + Float(n - trackStopShort) / Float(n) * .pi
        return (dir(-half, -r, 0, 1),
                dir(-half + r * cos(ae), r * sin(ae), cos(ae), sin(ae)))
    }()
    static let track = trackLane()

    static func length(_ pts: [CGPoint]) -> CGFloat {
        zip(pts, pts.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// 앞에서부터 fraction(0~1)만큼의 경로. 마지막 점이 "지금 달리는 위치"예요.
    static func partial(_ pts: [CGPoint], fraction: CGFloat) -> [CGPoint] {
        guard pts.count >= 2 else { return pts }
        let total = length(pts)
        guard total > 0 else { return [pts[0]] }
        var remaining = total * min(max(fraction, 0), 1)
        var out = [pts[0]]
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            let seg = hypot(b.x - a.x, b.y - a.y)
            if seg >= remaining {
                let t = seg > 0 ? remaining / seg : 0
                out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                return out
            }
            remaining -= seg
            out.append(b)
        }
        return out
    }

    // MARK: 내부 계산

    static func dist(_ a: RoutePoint, _ b: RoutePoint) -> Float {
        hypotf(a.x - b.x, a.y - b.y)
    }

    static func distanceToSegment(_ p: RoutePoint, _ a: RoutePoint, _ b: RoutePoint) -> Float {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0 else { return dist(p, a) }   // 시작=끝 (원점 회귀 코스)
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypotf(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}
