import SwiftUI
import UIKit

/// 앱 첫 화면: 권한을 받은 뒤, 내 건강 데이터로 만든 위젯을 실제 크기로 한눈에 보여줘요
/// (미리보기 페이지와 같은 구성: 스탠바이 → 홈 화면)
struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("didOnboard") private var didOnboard = false

    var body: some View {
        if didOnboard {
            // 앱 안에서만 별자리·경로 그림이 나타날 때 한 번 그려져요 (위젯은 움직이지 않아요)
            GalleryView()
                .environment(\.animateDrawings, true)
        } else {
            OnboardingView { didOnboard = true }
        }
    }
}

// MARK: - 처음 실행: 권한 받기

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    let onDone: () -> Void
    @State private var working = false
    /// 권한 안내 전에 RunView만 잠깐 보여 주는 시작 화면
    @State private var showsSplash = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 시작 화면과 앱 안내는 같은 배치예요. 시작 화면에서는 RunView만 보이고, 넘어가면 그 자리에 그대로 둔 채
        // 권한 안내와 시작하기 버튼만 텍스트 리빌로 나타나요 (로고 위치가 두 화면에서 같아요)
        intro
            .background(Color(.systemBackground))
        .task {
            // 1.5초 뒤 권한 안내로 (화면을 누르면 바로 넘어가요)
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(reduceMotion ? nil : .smoothOut(0.5)) { showsSplash = false }
        }
        .onTapGesture {
            guard showsSplash else { return }
            withAnimation(reduceMotion ? nil : .smoothOut(0.5)) { showsSplash = false }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 28) {
            Spacer()
            // 텍스트 리빌: 줄마다 12pt 아래·3pt 블러에서 0.5초 동안 올라오며 선명해져요. 다음 줄은 0.04초씩 늦게
            Text("RunView")
                .font(.system(size: 40, weight: .bold))
                .frame(maxWidth: .infinity)   // 가운데 정렬
                .accessibilityAddTraits(.isHeader)
            // 애플 HIG '권한 요청 전 화면': 앱이 꼭 필요한 권한(건강)만 처음에 묻고, 이유를 구체적으로 설명해요
            PermissionRow(symbol: "heart.text.square", title: "건강 데이터 접근",
                          detail: "건강 데이터에 러닝 기록으로 이 달의 누적 러닝과 지난 러닝 기록을 관리하세요.")
                .modifier(Reveal(delay: 0, active: !showsSplash))
            Spacer()
            Button {
                working = true
                Task {
                    // 버튼 하나, 누르면 바로 건강 권한 시스템 창이 열려요 (닫기·취소 없음) → 이어서 동기화
                    await model.refreshAll()
                    working = false
                    onDone()
                }
            } label: {
                HStack {
                    Spacer()
                    // HIG: "허용" 같은 말 대신 "시작하기". 누르면 건강 권한 창이 열려요
                    if working { ProgressView() } else { Text("시작하기").font(.system(size: 17, weight: .bold)).foregroundStyle(.primary) }
                    Spacer()
                }
                .padding(.vertical, 16)
            }
            .modifier(GlassButton())
            .disabled(working)
            .modifier(Reveal(delay: 0.04, active: !showsSplash))
        }
        .padding(28)
    }
}

/// 텍스트 리빌 (고퀄 트랜지션 13번): 12pt 아래, 3pt 블러, 투명에서 0.5초 동안 제자리로. 동작 줄이기면 페이드만
private struct Reveal: ViewModifier {
    let delay: Double
    /// true가 되는 순간 나타나요 (시작 화면이 끝날 때)
    let active: Bool
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .blur(radius: shown || reduceMotion ? 0 : 3)
            .allowsHitTesting(shown)
            .onAppear { if active { reveal() } }
            .onChange(of: active) { _, now in if now { reveal() } }
    }

    private func reveal() {
        withAnimation(.smoothOut(0.5).delay(delay)) { shown = true }
    }
}

/// "시작하기" 버튼: iOS 26 이상은 색 없는 리퀴드 글래스, 그 아래 버전은 회색 버튼
private struct GlassButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered).tint(.gray)
        }
    }
}

/// 시작 화면: 가운데 RunView 글자만
private struct PermissionRow: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 22)).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .bold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 위젯 모음 화면

struct GalleryView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    /// 홈 화면 위젯 크기 (아이폰, pt)
    private enum Size {
        static let small = CGSize(width: 162, height: 162)
        static let medium = CGSize(width: 342, height: 162)
        static let large = CGSize(width: 342, height: 358)
        static let extraLarge = CGSize(width: 342, height: 554)
    }

    private var date: Date { .now }

    /// 홈 화면 특대형 위젯을 쓸 수 있는 기기인지: 아이패드는 원래 되고, 아이폰은 iOS 27부터
    static var supportsExtraLarge: Bool {
        if UIDevice.current.userInterfaceIdiom == .pad { return true }
        if #available(iOS 27, *) { return true }
        return false
    }
    private var summary: RunSummary { RunSummary.make(runs: model.runs, at: date) }
    private var route: RunRoute? { RunRoute.find(for: summary.lastRun, in: model.routes) }
    /// 홈 화면은 시스템 라이트·다크를 따라요. 스탠바이는 늘 다크
    private var homePalette: RunPalette { scheme == .light ? .light : .day }
    private var widgetBackground: Color { homePalette.background }

    var body: some View {
        // 미리보기 페이지와 같은 배치: 가운데 정렬, 덩어리 사이 32, 소제목과 내용 사이 12
        ScrollView {
            VStack(spacing: 0) {
                Text("RunView")
                    .font(.system(size: 34, weight: .bold))
                    .padding(.bottom, 28)

                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 16)
                }

                // 스탠바이: 주간·야간 (넓으면 좌우, 좁으면 위아래)
                sideBySide(spacing: 24) {
                    mode("주간 모드") { standby(palette: .day) }
                } right: {
                    mode("야간 모드") { standby(palette: .night) }
                }

                // 홈 화면: 위젯마다 위에 이름과 설명 (위젯 추가 화면과 같은 글)
                VStack(spacing: 32) {
                    sideBySide {
                        HStack(alignment: .top, spacing: 18) {
                            titled(.stats, width: Size.small.width, twoLines: true) { card(Size.small) { stats(scale: 1) } }
                            titled(.last, width: Size.small.width, twoLines: true) { card(Size.small) { last(scale: 1) } }
                        }
                    } right: {
                        titled(.dashboard, width: Size.medium.width) {
                            card(Size.medium) {
                                CombinedRunView(layout: .medium, summary: summary, route: route, date: date,
                                                palette: homePalette, lastSync: model.lastSync)
                            }
                        }
                    }
                    sideBySide {
                        // 누적이 위(넓으면 왼쪽), 지난 러닝이 아래(오른쪽)
                        titled(.stats, width: Size.large.width) { card(Size.large) { stats(scale: 2.25) } }
                    } right: {
                        titled(.last, width: Size.large.width) { card(Size.large) { last(scale: 2.25) } }
                    }
                    // 특대형은 이 기기에서 쓸 수 있을 때만 보여줘요 (아이폰 iOS 27 이상, 또는 아이패드)
                    if Self.supportsExtraLarge {
                        titled(.dashboard, width: Size.extraLarge.width) {
                            card(Size.extraLarge) {
                                CombinedRunView(layout: .extraLarge, summary: summary, route: route, date: date,
                                                palette: homePalette, lastSync: model.lastSync)
                            }
                        }
                    }
                }
                .padding(.top, 32)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.refreshAll() }
    }

    // MARK: 조각

    /// 넓으면 좌우(화면을 반으로 나눠 각 칸 가운데), 안 들어가면 위아래(가운데 정렬)
    private func sideBySide<L: View, R: View>(spacing: CGFloat = 32, @ViewBuilder _ left: () -> L,
                                              @ViewBuilder right: () -> R) -> some View {
        let l = left(), r = right()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 24) {
                l.frame(maxWidth: .infinity)
                r.frame(maxWidth: .infinity)
            }
            VStack(spacing: spacing) { l; r }
        }
    }

    /// 스탠바이 소제목(가운데) + 기기 한 대
    private func mode<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 12) {
            Text(title).font(.system(size: 15, weight: .semibold))
            content()
        }
    }

    /// 위젯 이름(굵게) + 설명(흐리게) + 위젯. 위젯 폭에 맞춰 가운데로 줄바꿈해요
    /// twoLines: 작은 위젯 두 개처럼 나란히 놓일 때, 설명이 한 줄이어도 두 줄 높이를 잡아 카드 위치를 맞춰요
    private func titled<Content: View>(_ info: WidgetInfo, width: CGFloat, twoLines: Bool = false,
                                       @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Text(info.name).font(.system(size: 15, weight: .bold))
            Text(info.description).font(.system(size: 12)).foregroundStyle(.secondary)
                .lineLimit(twoLines ? 2 : nil, reservesSpace: twoLines)
                .padding(.top, 3).padding(.bottom, 12)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .multilineTextAlignment(.center)
        .frame(width: width)
    }

    /// 위젯 한 장: 실제 크기, 둥근 모서리, 바탕색, 그림자
    private func card<Content: View>(_ size: CGSize, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(width: size.width, height: size.height)
            .background(widgetBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(scheme == .light ? 0.18 : 0), radius: 7, y: 4)
    }

    private func stats(scale: CGFloat, palette: RunPalette? = nil) -> some View {
        StatsView(summary: summary, date: date, palette: palette ?? homePalette, lastSync: model.lastSync)
            .padding(RunPalette.widgetPadding * scale)
            .environment(\.runScale, scale)
    }

    private func last(scale: CGFloat, palette: RunPalette? = nil) -> some View {
        LastRunView(run: summary.lastRun, route: route, date: date, palette: palette ?? homePalette, lastSync: model.lastSync)
            .padding(RunPalette.widgetPadding * scale)
            .environment(\.runScale, scale)
    }

    /// 충전 중 가로로 눕힌 아이폰 18 프로(검은 프레임) 안의 스탠바이: 왼쪽 누적, 오른쪽 지난 러닝
    private func standby(palette: RunPalette) -> some View {
        let width: CGFloat = 342, height = width * 1206 / 2622
        let side = height - 24
        let scale = side / 170
        return HStack(spacing: 12) {
            stats(scale: scale, palette: palette).frame(width: side, height: side)
            last(scale: scale, palette: palette).frame(width: side, height: side)
        }
        .frame(width: width, height: height)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color(white: 0.2), lineWidth: 3))
        .shadow(color: .black.opacity(0.18), radius: 7, y: 4)
    }

}

#Preview {
    ContentView().environmentObject(AppModel())
}
