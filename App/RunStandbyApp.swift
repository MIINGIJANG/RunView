import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        HealthSync.shared.startObserving()
        BackgroundRefresh.register()
        BackgroundRefresh.schedule()
        return true
    }
}

@main
struct RunStandbyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    /// 처음 실행 화면에서 권한을 받기 전에는 권한 창을 띄우지 않아요
    @AppStorage("didOnboard") private var didOnboard = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)   // 라이트·다크는 시스템 설정을 따라요
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, didOnboard {
                Task { await model.refreshAll() }
            } else if phase == .background {
                BackgroundRefresh.schedule()
            }
        }
    }
}
