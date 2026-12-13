import SwiftUI
import WebKit
import UIKit

enum SafeAreaMode: String, CaseIterable {
    case immersive = "immersive"
    case boxed = "boxed"

    var label: String {
        switch self {
        case .immersive: return "原生铺满避让"
        case .boxed: return "安全区边框"
        }
    }
}

enum DuoDisplayState: String {
    case outer = "outer"
    case inner = "inner"

    var label: String {
        switch self {
        case .outer: return "外屏 / 紧凑"
        case .inner: return "内屏展开"
        }
    }
}

/// Custom WKWebView that spans full-bleed edge-to-edge while preserving real hardware safeAreaInsets
/// (which SwiftUI's .ignoresSafeArea() would otherwise strip to .zero), ensuring CSS env(safe-area-inset-*)
/// and the game's JS safe-area probe always receive accurate hardware cutout / home-indicator insets.
final class FullBleedSafeAreaWebView: WKWebView {
    var hardwareSafeAreaInsets: UIEdgeInsets = .zero {
        didSet {
            if oldValue != hardwareSafeAreaInsets {
                safeAreaInsetsDidChange()
            }
        }
    }

    var forwardHardwareSafeArea: Bool = true {
        didSet {
            if oldValue != forwardHardwareSafeArea {
                safeAreaInsetsDidChange()
            }
        }
    }

    override var safeAreaInsets: UIEdgeInsets {
        if forwardHardwareSafeArea {
            let winInsets = window?.safeAreaInsets ?? .zero
            return UIEdgeInsets(
                top: max(hardwareSafeAreaInsets.top, winInsets.top),
                left: max(hardwareSafeAreaInsets.left, winInsets.left),
                bottom: max(hardwareSafeAreaInsets.bottom, winInsets.bottom),
                right: max(hardwareSafeAreaInsets.right, winInsets.right)
            )
        }
        return super.safeAreaInsets
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        safeAreaInsetsDidChange()
    }
}

final class WebViewModel: ObservableObject {
    static let gameURL = URL(string: "https://einoow.com/kanto-tactics")!

    @Published var isLoading: Bool = true
    @Published var hasLoadedOnce: Bool = false
    @Published var loadProgress: Double = 0.0
    @Published var errorMessage: String? = nil

    @Published var displayState: DuoDisplayState = .outer
    @Published var currentWindowSize: CGSize = .zero
    @Published var currentHardwareInsets: UIEdgeInsets = .zero

    @Published var outerPageZoom: Double {
        didSet {
            UserDefaults.standard.set(outerPageZoom, forKey: "kt_duo_zoom_outer")
            applyCurrentZoom()
            scheduleViewportReflow()
        }
    }

    @Published var innerPageZoom: Double {
        didSet {
            UserDefaults.standard.set(innerPageZoom, forKey: "kt_duo_zoom_inner")
            applyCurrentZoom()
            scheduleViewportReflow()
        }
    }

    /// Extra top breathing room on Outer Portrait (punch-hole camera / status area when statusBarHidden=true)
    @Published var outerTopExtraPadding: Double {
        didSet {
            UserDefaults.standard.set(outerTopExtraPadding, forKey: "kt_duo_outer_top_pad")
            updateWebViewSafeArea()
            scheduleViewportReflow()
        }
    }

    @Published var safeAreaMode: SafeAreaMode {
        didSet {
            UserDefaults.standard.set(safeAreaMode.rawValue, forKey: "kt_duo_safe_area_mode")
            updateWebViewSafeArea()
            scheduleViewportReflow()
        }
    }

    @Published var orientationMode: OrientationMode {
        didSet {
            AppDelegate.applyOrientation(orientationMode)
            scheduleViewportReflow()
        }
    }

    var activePageZoom: Double {
        get {
            displayState == .inner ? innerPageZoom : outerPageZoom
        }
        set {
            if displayState == .inner {
                innerPageZoom = newValue
            } else {
                outerPageZoom = newValue
            }
        }
    }

    weak var webView: FullBleedSafeAreaWebView?
    private var reflowWorkItems: [DispatchWorkItem] = []

    init() {
        let savedOuter = UserDefaults.standard.double(forKey: "kt_duo_zoom_outer")
        self.outerPageZoom = savedOuter > 0 ? savedOuter : 1.0

        let savedInner = UserDefaults.standard.double(forKey: "kt_duo_zoom_inner")
        self.innerPageZoom = savedInner > 0 ? savedInner : 1.0

        if UserDefaults.standard.object(forKey: "kt_duo_outer_top_pad") != nil {
            self.outerTopExtraPadding = UserDefaults.standard.double(forKey: "kt_duo_outer_top_pad")
        } else {
            self.outerTopExtraPadding = 10.0
        }

        let savedSafeArea = UserDefaults.standard.string(forKey: "kt_duo_safe_area_mode") ?? SafeAreaMode.immersive.rawValue
        self.safeAreaMode = SafeAreaMode(rawValue: savedSafeArea) ?? .immersive

        let savedOrientation = UserDefaults.standard.string(forKey: "kt_duo_orientation_mode") ?? OrientationMode.auto.rawValue
        self.orientationMode = OrientationMode(rawValue: savedOrientation) ?? .auto
    }

    func updateGeometry(size: CGSize, safeArea: EdgeInsets, horizontalSizeClass: UserInterfaceSizeClass?) {
        let newState: DuoDisplayState
        if horizontalSizeClass == .regular || min(size.width, size.height) >= 560 {
            newState = .inner
        } else {
            newState = .outer
        }

        let uiInsets = UIEdgeInsets(
            top: safeArea.top,
            left: safeArea.leading,
            bottom: safeArea.bottom,
            right: safeArea.trailing
        )

        let sizeChanged = abs(currentWindowSize.width - size.width) > 0.5 || abs(currentWindowSize.height - size.height) > 0.5
        let insetsChanged = currentHardwareInsets != uiInsets
        let stateChanged = displayState != newState

        currentWindowSize = size
        currentHardwareInsets = uiInsets
        if stateChanged {
            displayState = newState
        }

        if sizeChanged || insetsChanged || stateChanged {
            updateWebViewSafeArea()
            applyCurrentZoom()
            scheduleViewportReflow()
        }
    }

    func updateWebViewSafeArea() {
        guard let webView = webView else { return }
        let isOuterPortrait = displayState == .outer && currentWindowSize.height > currentWindowSize.width
        let extraTop = isOuterPortrait ? CGFloat(outerTopExtraPadding) : 0
        var adjusted = currentHardwareInsets
        adjusted.top = max(adjusted.top, extraTop)
        webView.forwardHardwareSafeArea = (safeAreaMode == .immersive)
        webView.hardwareSafeAreaInsets = adjusted
    }

    func applyCurrentZoom() {
        guard let webView = webView else { return }
        let target = activePageZoom
        if abs(webView.pageZoom - target) > 0.001 {
            webView.pageZoom = target
        }
    }

    /// Multi-stage reflow wave across 60ms..1500ms so both layout-Bh_LflOD.js (450ms safe-area probe)
    /// and React-Three-Fiber's HybridScene ResizeObserver / camera.setViewOffset re-center the 3D hex board
    /// accurately after outer/inner fold, rotation, or pageZoom changes.
    func scheduleViewportReflow() {
        for item in reflowWorkItems {
            item.cancel()
        }
        reflowWorkItems.removeAll()

        let syncJS = """
        (function() {
            window.scrollTo(0, 0);
            var w = window.innerWidth;
            var h = window.innerHeight;
            var sceneWrap = document.querySelector('.scene > div');
            if (sceneWrap && w > 0 && h > 0) {
                sceneWrap.style.width = (w - 0.5) + 'px';
                sceneWrap.style.height = (h - 0.5) + 'px';
                requestAnimationFrame(function() {
                    sceneWrap.style.width = '100%';
                    sceneWrap.style.height = '100%';
                    window.dispatchEvent(new Event('resize'));
                });
            }
            window.dispatchEvent(new Event('resize'));
            if (window.visualViewport) {
                try { window.visualViewport.dispatchEvent(new Event('resize')); } catch (e) {}
            }
        })();
        """

        let delays: [TimeInterval] = [0.06, 0.25, 0.58, 1.05, 1.55]
        for delay in delays {
            let work = DispatchWorkItem { [weak self] in
                guard let webView = self?.webView else { return }
                webView.scrollView.setContentOffset(.zero, animated: false)
                webView.evaluateJavaScript(syncJS, completionHandler: nil)
            }
            reflowWorkItems.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    func reload() {
        errorMessage = nil
        isLoading = true
        if let webView = webView {
            if webView.url == nil {
                webView.load(URLRequest(url: Self.gameURL))
            } else {
                webView.reload()
            }
        }
    }

    func goHome() {
        errorMessage = nil
        isLoading = true
        webView?.load(URLRequest(url: Self.gameURL))
    }

    func clearCacheAndReload() {
        let dataTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache
        ]
        WKWebsiteDataStore.default().removeData(ofTypes: dataTypes, modifiedSince: .distantPast) { [weak self] in
            DispatchQueue.main.async {
                self?.goHome()
            }
        }
    }
}

struct GameWebView: UIViewRepresentable {
    @ObservedObject var viewModel: WebViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> FullBleedSafeAreaWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = false
        config.allowsPictureInPictureMediaPlayback = false

        config.userContentController.add(context.coordinator, name: "ktHaptics")

        let iphoneDuoAdaptJS = """
        (function() {
            var vp = document.querySelector('meta[name="viewport"]');
            var desired = 'width=device-width, initial-scale=1.0, maximum-scale=1.0, minimum-scale=1.0, user-scalable=no, viewport-fit=cover';
            if (vp) {
                vp.setAttribute('content', desired);
            } else {
                vp = document.createElement('meta');
                vp.name = 'viewport';
                vp.content = desired;
                if (document.head) document.head.appendChild(vp);
            }

            var style = document.createElement('style');
            style.id = 'kt-iphone-duo-adapt';
            style.innerHTML = `
                html, body {
                    -webkit-touch-callout: none !important;
                    overscroll-behavior: none !important;
                    width: 100% !important;
                    height: 100% !important;
                    margin: 0 !important;
                    padding: 0 !important;
                }
                *:not(input):not(textarea) {
                    -webkit-user-select: none !important;
                    user-select: none !important;
                }
                input, textarea {
                    -webkit-user-select: text !important;
                    user-select: text !important;
                    font-size: 16px !important;
                }

                /* 1. Force WebGL board wrapper & canvas to always fill current viewport */
                .scene,
                .scene > div,
                .scene canvas[data-kt-board] {
                    width: 100% !important;
                    height: 100% !important;
                }

                /* 2. Hide floating Discord/X badge so it never collides with top stage bar */
                .dc-mini {
                    display: none !important;
                }

                /* 3. Hub safe-area padding across iPhone Duo outer & inner displays */
                .hub-herot {
                    padding-left: max(18px, env(safe-area-inset-left)) !important;
                    padding-right: max(18px, env(safe-area-inset-right)) !important;
                    box-sizing: border-box !important;
                }
                .hub-games {
                    padding-left: max(18px, env(safe-area-inset-left)) !important;
                    padding-right: max(18px, env(safe-area-inset-right)) !important;
                    padding-bottom: max(18px, env(safe-area-inset-bottom)) !important;
                    box-sizing: border-box !important;
                }
                @media (orientation: landscape) and (max-height: 520px) {
                    .hub-rail .hub-hero {
                        min-height: 290px !important;
                        padding-top: max(44px, env(safe-area-inset-top)) !important;
                        box-sizing: border-box !important;
                    }
                }
                @media (orientation: landscape) and (min-height: 521px) and (max-width: 1099px) {
                    .hub-rail .hub-top,
                    .hub-rail .hub-hero {
                        padding-top: env(safe-area-inset-top) !important;
                    }
                }

                /* 4. iPhone Duo OUTER PORTRAIT (466x678, data-layout="portrait"):
                   - Slightly compact card height on short portrait so the hex board gets more vertical room
                   - Dock [Stats][Items][Bag] inline on the right side of the Fight button row (single-player),
                     clearing them completely off the bottom-right corner of the hex board! */
                @media (orientation: portrait) and (max-height: 760px) {
                    html[data-layout="portrait"] {
                        --card-h: 76px !important;
                    }
                }
                html[data-layout="portrait"]:not([data-pvp]) .app:has(.itembar.bag:not(:has(.it-slot))):not(:has(.cs-btn)) .bottom > :is(.fight, .combatpanel) {
                    margin-right: 98px !important;
                    width: auto !important;
                }
                html[data-layout="portrait"]:not([data-pvp]) .app:has(.itembar.bag:not(:has(.it-slot))):has(.cs-btn) .bottom > :is(.fight, .combatpanel) {
                    margin-right: 144px !important;
                    width: auto !important;
                }
                html[data-layout="portrait"]:not([data-pvp]) .app .itembar.bag:not(:has(.it-slot)) {
                    --isz: 42px !important;
                    margin-bottom: -51px !important;
                    z-index: 15 !important;
                }

                /* 5. iPhone Duo OUTER LANDSCAPE (678x466, data-layout="landscape"):
                   Move [Bag][Items][Stats] out of the top-center (where they covered the "普通·2/13" wave chip)
                   down into the empty bottom-left grass strip below the 2-column bench, symmetric with Fight! */
                html[data-layout="landscape"] .app .itembar.bag:not(:has(.it-slot)) {
                    --isz: 40px !important;
                    left: calc(8px + var(--ins, 0px)) !important;
                    top: auto !important;
                    bottom: calc(var(--strip-b, 4px) + var(--strip-h, 72px) + 8px) !important;
                    z-index: 15 !important;
                }

                /* 6. iPhone Duo INNER LANDSCAPE (890x626, desktop + narrow):
                   Shift bag to far-left margin clear of Meowth & bottom-left hexes */
                html[data-layout="desktop"][data-hud="narrow"] .app .itembar.bag:not(:has(.it-slot)) {
                    left: max(10px, env(safe-area-inset-left)) !important;
                }

                .hub-scroll::-webkit-scrollbar,
                .hub-dock::-webkit-scrollbar,
                .avt-strip::-webkit-scrollbar {
                    display: none !important;
                    width: 0 !important;
                    height: 0 !important;
                }
            `;
            if (document.head) {
                document.head.appendChild(style);
            }

            // Watch root resize inside JS as well so delayed layout settles re-notify Three.js & HUD
            if (window.ResizeObserver && document.documentElement) {
                var roTimer1 = 0, roTimer2 = 0;
                var ro = new ResizeObserver(function() {
                    clearTimeout(roTimer1);
                    clearTimeout(roTimer2);
                    roTimer1 = setTimeout(function() {
                        window.dispatchEvent(new Event('resize'));
                    }, 480);
                    roTimer2 = setTimeout(function() {
                        window.dispatchEvent(new Event('resize'));
                    }, 1050);
                });
                ro.observe(document.documentElement);
            }

            try {
                Object.defineProperty(navigator, 'vibrate', {
                    configurable: true,
                    writable: true,
                    value: function(pattern) {
                        try {
                            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.ktHaptics) {
                                var ms = Array.isArray(pattern) ? (pattern[0] || 10) : (Number(pattern) || 10);
                                window.webkit.messageHandlers.ktHaptics.postMessage(ms);
                                return true;
                            }
                        } catch (e) {}
                        return false;
                    }
                });
            } catch (e) {}
        })();
        """

        let userScript = WKUserScript(
            source: iphoneDuoAdaptJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(userScript)

        let webView = FullBleedSafeAreaWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.scrollView.delegate = context.coordinator
        webView.isOpaque = false
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = false
        webView.pageZoom = viewModel.activePageZoom

        let bgColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 1.0)
        webView.backgroundColor = bgColor
        webView.scrollView.backgroundColor = bgColor
        webView.scrollView.bounces = false
        webView.scrollView.bouncesZoom = false
        webView.scrollView.minimumZoomScale = 1.0
        webView.scrollView.maximumZoomScale = 1.0
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false

        #if DEBUG
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        #endif

        context.coordinator.observeProgress(of: webView)
        viewModel.webView = webView
        viewModel.updateWebViewSafeArea()

        let request = URLRequest(url: WebViewModel.gameURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30)
        webView.load(request)

        return webView
    }

    func updateUIView(_ uiView: FullBleedSafeAreaWebView, context: Context) {
        let targetZoom = viewModel.activePageZoom
        if abs(uiView.pageZoom - targetZoom) > 0.001 {
            uiView.pageZoom = targetZoom
            viewModel.scheduleViewportReflow()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIScrollViewDelegate, WKScriptMessageHandler {
        private let viewModel: WebViewModel
        private var progressObservation: NSKeyValueObservation?
        private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
        private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)

        init(viewModel: WebViewModel) {
            self.viewModel = viewModel
            super.init()
            lightHaptic.prepare()
            mediumHaptic.prepare()
        }

        deinit {
            progressObservation?.invalidate()
        }

        func observeProgress(of webView: WKWebView) {
            progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
                DispatchQueue.main.async {
                    self?.viewModel.loadProgress = webView.estimatedProgress
                }
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            return nil
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "ktHaptics" else { return }
            let ms = (message.body as? NSNumber)?.intValue ?? 10
            DispatchQueue.main.async {
                if ms >= 25 {
                    self.mediumHaptic.impactOccurred()
                    self.mediumHaptic.prepare()
                } else {
                    self.lightHaptic.impactOccurred()
                    self.lightHaptic.prepare()
                }
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.viewModel.isLoading = true
                self.viewModel.errorMessage = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.viewModel.isLoading = false
                self.viewModel.hasLoadedOnce = true
                self.viewModel.errorMessage = nil
                self.viewModel.updateWebViewSafeArea()
                self.viewModel.applyCurrentZoom()
                self.viewModel.scheduleViewportReflow()
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        private func handleError(_ error: Error) {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                return
            }
            DispatchQueue.main.async {
                self.viewModel.isLoading = false
                self.viewModel.errorMessage = error.localizedDescription
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if navigationAction.targetFrame == nil {
                if let host = url.host?.lowercased(), host.contains("einoow.com") {
                    webView.load(navigationAction.request)
                } else if url.scheme == "http" || url.scheme == "https" {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                if let host = url.host?.lowercased(), host.contains("einoow.com") {
                    webView.load(navigationAction.request)
                } else if url.scheme == "http" || url.scheme == "https" {
                    UIApplication.shared.open(url)
                }
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            guard let presenter = topViewController() else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: "Kanto Tactics", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler() })
            presenter.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            guard let presenter = topViewController() else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: "Kanto Tactics", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
            presenter.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            guard let presenter = topViewController() else {
                completionHandler(nil)
                return
            }
            let alert = UIAlertController(title: "Kanto Tactics", message: prompt, preferredStyle: .alert)
            alert.addTextField { textField in
                textField.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            presenter.present(alert, animated: true)
        }

        private func topViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let root = scenes.first(where: { $0.activationState == .foregroundActive })?.windows.first(where: { $0.isKeyWindow })?.rootViewController
                ?? scenes.first?.windows.first?.rootViewController
            var top = root
            while let presented = top?.presentedViewController {
                top = presented
            }
            return top
        }
    }
}
