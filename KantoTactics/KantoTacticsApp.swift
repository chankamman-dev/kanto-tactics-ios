import SwiftUI
import UIKit

enum OrientationMode: String, CaseIterable {
    case landscape = "landscape"
    case auto = "auto"

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .landscape: return .landscape
        case .auto: return .allButUpsideDown
        }
    }

    var label: String {
        switch self {
        case .landscape: return "锁定横屏"
        case .auto: return "自动旋转"
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = {
        let saved = UserDefaults.standard.string(forKey: "kt_orientation_mode") ?? OrientationMode.landscape.rawValue
        return (OrientationMode(rawValue: saved) ?? .landscape).mask
    }()

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return Self.orientationLock
    }

    static func applyOrientation(_ mode: OrientationMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "kt_orientation_mode")
        orientationLock = mode.mask

        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        if #available(iOS 16.0, *) {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mode.mask)) { _ in }
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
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
