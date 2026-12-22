import Foundation

/// 위젯 이름과 설명. 위젯 추가 화면(RunWidgets.swift)과 앱의 위젯 모음 화면이 같은 글을 쓰도록 한곳에 둬요.
struct WidgetInfo {
    let name: String
    let description: String

    static let stats = WidgetInfo(name: "누적 러닝", description: "이 달의 누적 러닝을 관리하세요.")
    static let last = WidgetInfo(name: "지난 러닝", description: "지난 러닝 기록을 관리하세요.")
    static let dashboard = WidgetInfo(name: "RunView", description: "이 달의 누적 러닝과 지난 러닝 기록을 함께 관리하세요.")
}
