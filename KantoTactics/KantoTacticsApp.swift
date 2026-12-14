import SwiftUI
import UIKit

enum OrientationMode: String, CaseIterable {
    case auto = "auto"
    case landscape = "landscape"
    case portrait = "portrait"

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .auto: return .all
        case .landscape: return .landscape
        case .portrait: return .portrait
        }
    }

    var label: String {
        switch self {
        case .auto: return "全方向自适应"
        case .landscape: return "锁定横屏"
        case .portrait: return "锁定竖屏"
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = {
        let saved = UserDefaults.standard.string(forKey: "kt_duo_orientation_mode") ?? OrientationMode.auto.rawValue
        return (OrientationMode(rawValue: saved) ?? .auto).mask
    }()

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return Self.orientationLock
    }

    static func applyOrientation(_ mode: OrientationMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "kt_duo_orientation_mode")
        orientationLock = mode.mask

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        if #available(iOS 16.0, *) {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mode.mask)) { _ in }
        }
    }
}

@main
struct KantoTacticsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}
