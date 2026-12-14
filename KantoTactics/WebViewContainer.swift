import SwiftUI
import WebKit
import Network

@MainActor final class WebViewModel: ObservableObject {
    static let gameURL = URL(string: "https://einoow.com/playables/kanto-tactics/index.html")!
    static let homeURL = URL(string: "https://einoow.com/kanto-tactics")!
    @Published var isLoading = true
    @Published var hasLoadedOnce = false
    @Published var loadProgress = 0.0
    @Published var errorMessage: String?
    @Published var importError: String?
    @Published var importing = false
    @Published var layout = DuoLayout.empty
    @Published var offline = false
    @Published var mode: Source = LocalWeb.active != nil && UserDefaults.standard.bool(forKey: "kt_use_folder") ? .folder : .site
    @Published var alternate = false { didSet { host?.setNeedsLayout() } }
    @Published var extra = UserDefaults.standard.double(forKey: "kt_duo_outer_top_pad") {
        didSet { UserDefaults.standard.set(extra, forKey: "kt_duo_outer_top_pad"); host?.setNeedsLayout() }
    }
    @Published var orientationMode = OrientationMode(rawValue: UserDefaults.standard.string(forKey: "kt_duo_orientation_mode") ?? "") ?? .auto {
        didSet { AppDelegate.applyOrientation(orientationMode) }
    }
    @Published var revision = 0
    enum Source: String {
        case site = "官方游戏"
        case cached = "浏览缓存"
        case folder = "本地资源"
        case home = "官网"
    }
    weak var host: GameSurface?
    private let monitor = NWPathMonitor()
    private var started = false
    private var reflow: DispatchWorkItem?
    private var timeout: DispatchWorkItem?
    private var attemptedFallback = false

    func attach(_ view: GameSurface) {
        host = view
        if started { open(mode); return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self else { return }
                self.offline = path.status != .satisfied
                if self.host?.initialLoad == true {
                    self.host?.initialLoad = false
                    var start = self.mode == .folder ? Source.folder : (self.offline ? .cached : .site)
                    #if targetEnvironment(simulator)
                    if Probe.blocked { start = .cached }
                    if Probe.fixture { start = .folder }
                    #endif
                    self.open(start)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "kt.path"))
    }

    deinit { monitor.cancel() }

    func preferred(_ pose: Pose) -> Double {
        let defaults = UserDefaults.standard
        let key = "kt_zoom_" + pose.rawValue
        let saved = defaults.double(forKey: defaults.object(forKey: key) != nil ? key :
            (pose.compact ? "kt_duo_zoom_outer" : "kt_duo_zoom_inner"))
        return pose == .outerLandscape && saved > 0 ? max(0.9, saved) : saved
    }
    func setZoom(_ zoom: Double) {
        UserDefaults.standard.set(zoom, forKey: "kt_zoom_" + layout.pose.rawValue)
        revision += 1
        host?.setNeedsLayout()
    }

    func refreshViewport() {
        reflow?.cancel()
        let job = DispatchWorkItem { [weak self] in
            guard let host = self?.host else { return }
            host.syncViewport()
        }
        reflow = job
        DispatchQueue.main.asyncAfter(deadline: .now()+0.085, execute: job)
    }

    func open(_ source: Source, fallback: Bool = false) {
        guard let host else { return }
        let web = host.web
        web.stopLoading()
        attemptedFallback = fallback
        mode = source
        host.scheme.enabled = source == .folder
        UserDefaults.standard.set(source == .folder, forKey: "kt_use_folder")
        errorMessage = nil
        isLoading = true
        hasLoadedOnce = false
        loadProgress = 0
        let url = source == .folder ? LocalWeb.home : (source == .home ? Self.homeURL : Self.gameURL)
        let policy: URLRequest.CachePolicy = source == .cached ? .returnCacheDataDontLoad : .useProtocolCachePolicy
        web.load(URLRequest(url: url, cachePolicy: policy, timeoutInterval: 22))
        timeout?.cancel()
        let job = DispatchWorkItem { [weak self] in
            guard let self, self.isLoading else { return }
            self.host?.web.stopLoading()
            self.failed(URLError(.timedOut))
        }
        timeout = job
        DispatchQueue.main.asyncAfter(deadline: .now()+32, execute: job)
    }

    func finished() {
        timeout?.cancel()
        isLoading = false
        hasLoadedOnce = true
        errorMessage = nil
        refreshViewport()
        if mode == .cached {
            let job = DispatchWorkItem { [weak self] in
                self?.host?.web.evaluateJavaScript("!!document.querySelector('.app,.hub,.scene')") { result,_ in
                    guard let self, self.mode == .cached, result as? Bool == false else { return }
                    self.errorMessage = "未能从缓存打开游戏。请联网重新进入，或载入本地文件夹。"
                }
            }
            timeout = job
            DispatchQueue.main.asyncAfter(deadline: .now()+15, execute: job)
        }
    }

    func failed(_ error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        timeout?.cancel()
        if mode == .site && !attemptedFallback && !hasLoadedOnce && ns.domain == NSURLErrorDomain &&
            [-1001,-1003,-1004,-1005,-1006,-1009].contains(ns.code) {
            open(.cached, fallback: true)
            return
        }
        isLoading = false
        errorMessage = mode == .cached ? "没有可用的完整浏览缓存。请联网打开一次游戏，或导入可离线运行的网页文件夹。" : error.localizedDescription
    }

    func clearBrowserCache() {
        WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeDiskCache,WKWebsiteDataTypeMemoryCache],
                                                 modifiedSince: .distantPast) { [weak self] in
            self?.open(.site)
        }
    }

    func install(_ url: URL) {
        importing = true
        Task {
            do {
                let id = try await Task.detached(priority: .userInitiated) { try LocalWeb.install(from: url) }.value
                let old = LocalWeb.active
                UserDefaults.standard.set(id, forKey: "kt_folder")
                open(.folder)
                if let old, old.lastPathComponent != id {
                    Task.detached { try? FileManager.default.removeItem(at: old) }
                }
            } catch { importError = error.localizedDescription }
            importing = false
        }
    }
}

// The game mirrors either side inset onto both edges. Route corner occlusions
// to the HUD instead, retaining the real home indicator and any top inset.
final class FieldWebView: WKWebView {
    var fieldInsets: UIEdgeInsets? {
        didSet {
            if oldValue != fieldInsets { safeAreaInsetsDidChange() }
        }
    }
    override var safeAreaInsets: UIEdgeInsets { fieldInsets ?? super.safeAreaInsets }
}

// Native bounds represent the CSS viewport. Uniform scaling also transforms hit testing.
final class GameSurface: UIView {
    let web: FieldWebView
    let scheme = LocalScheme()
    weak var model: WebViewModel?
    var initialLoad = true
    private var last = DuoLayout.empty

    init(model: WebViewModel, delegate: GameWebView.Coordinator) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = false
        config.setURLSchemeHandler(scheme, forURLScheme: "ktlocal")
        config.userContentController.add(delegate, name: "ktHaptics")
        if let url = Bundle.main.url(forResource: "Viewport", withExtension: "js"),
           let script = try? String(contentsOf: url, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        #if targetEnvironment(simulator)
        Probe.prepare(config)
        #endif
        web = FieldWebView(frame: .zero, configuration: config)
        self.model = model
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(web)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.navigationDelegate = delegate
        web.uiDelegate = delegate
        web.allowsLinkPreview = false
        web.allowsBackForwardNavigationGestures = false
        web.scrollView.bounces = false
        web.scrollView.bouncesZoom = false
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        delegate.observeProgress(of: web)
        #if targetEnvironment(simulator)
        Probe.observe(self)
        #endif
    }
    required init?(coder: NSCoder) { fatalError() }

    func syncViewport() {
        guard !last.play.isEmpty else { return }
        web.evaluateJavaScript(last.viewportScript, completionHandler: nil)
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let window, let model else { return }
        let safe = convert(window.safeAreaLayoutGuide.layoutFrame, from: window).intersection(bounds)
        guard safe.width > 150, safe.height > 150 else { return }
        var cameras: [CGRect] = [], folds: [CGRect] = []
        if #available(iOS 27.1, *) {
            cameras = reservedRegions(kind: .occlusion).map(\.frame)
            folds = reservedRegions(kind: .division).map(\.frame)
        }
        let layout = DuoLayout(size: bounds.size, safe: safe, cameras: cameras, folds: folds,
            alternate: model.alternate, extraTop: model.extra, preferred: model.preferred(Pose(bounds.size)))
        guard last != layout else { return }
        last = layout
        let z = layout.zoom, rect = layout.play
        UIView.performWithoutAnimation {
            web.bounds = CGRect(x: 0, y: 0, width: rect.width/z, height: rect.height/z)
            web.center = CGPoint(x: rect.midX, y: rect.midY)
            web.transform = CGAffineTransform(scaleX: z, y: z)
            web.fieldInsets = layout.edgeToEdge
                ? UIEdgeInsets(top: layout.top/z, left: 0, bottom: layout.home/z, right: 0)
                : nil
        }
        DispatchQueue.main.async { [weak self] in
            guard self?.last == layout else { return }
            self?.model?.layout = layout
            self?.model?.refreshViewport()
        }
    }
}

struct GameWebView: UIViewRepresentable {
    @ObservedObject var model: WebViewModel
    func makeCoordinator() -> Coordinator { Coordinator(viewModel: model) }
    func makeUIView(context: Context) -> GameSurface {
        let surface = GameSurface(model: model, delegate: context.coordinator)
        model.attach(surface)
        return surface
    }
    func updateUIView(_ view: GameSurface, context: Context) { view.setNeedsLayout() }
    static func dismantleUIView(_ view: GameSurface, coordinator: Coordinator) {
        view.web.configuration.userContentController.removeScriptMessageHandler(forName: "ktHaptics")
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let viewModel: WebViewModel
        private var progressObservation: NSKeyValueObservation?
        private var lastHaptic: TimeInterval = 0
        private let feedback = UIImpactFeedbackGenerator(style: .light)
        init(viewModel: WebViewModel) { self.viewModel = viewModel; super.init() }
        func observeProgress(of web: WKWebView) {
            progressObservation = web.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
                DispatchQueue.main.async { self?.viewModel.loadProgress = web.estimatedProgress }
            }
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            let now = ProcessInfo.processInfo.systemUptime
            guard message.frameInfo.isMainFrame, now - lastHaptic > 0.05 else { return }
            lastHaptic = now
            feedback.impactOccurred(intensity: (message.body as? Int ?? 10) >= 25 ? 1 : 0.55)
        }
        func webView(_ web: WKWebView, didCommit navigation: WKNavigation!) {
            viewModel.host?.syncViewport()
        }
        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) { viewModel.finished() }
        func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { viewModel.failed(error) }
        func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { viewModel.failed(error) }
        func webViewWebContentProcessDidTerminate(_ web: WKWebView) {
            viewModel.open(viewModel.offline && viewModel.mode == .site ? .cached : viewModel.mode)
        }
        func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            let host = url.host?.lowercased() ?? ""
            let local = url.scheme == "ktlocal" && host == "game"
            let official = url.scheme == "https" && (host == "einoow.com" || host.hasSuffix(".einoow.com"))
            if viewModel.mode == .folder {
                decisionHandler(local ? .allow : .cancel)
            } else if official && action.targetFrame == nil {
                decisionHandler(.cancel)
                web.load(action.request)
            } else if official || url.absoluteString == "about:blank" || (action.targetFrame?.isMainFrame == false && !local) {
                decisionHandler(.allow)
            } else {
                if action.navigationType == .linkActivated && url.scheme == "https" { UIApplication.shared.open(url) }
                decisionHandler(.cancel)
            }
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
