import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model = WebViewModel()
    @Environment(\.scenePhase) private var phase
    @State private var showMenu = false
    @State private var pick = false
    @State private var prompt = false
    @State private var resetCache = false
    @State private var pending: WebViewModel.Source?
    @AppStorage("kt_fab_on_left") private var left = false
    @AppStorage("kt_fab_y_ratio") private var ratio = 0.27
    @AppStorage("kt_moved") private var moved = false
    @GestureState private var offset: CGSize = .zero
    private let mint = Color(red: 0.40, green: 0.92, blue: 0.80)
    private let dark = Color(red: 0.06, green: 0.08, blue: 0.14)
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–" }

    var body: some View {
        GeometryReader { geo in
            let layout = model.layout
            let play = layout.controls.isEmpty ? CGRect(origin: .zero, size: geo.size) : layout.controls
            let panel = layout.freePane ?? play
            ZStack {
                dark
                GameWebView(model: model)
                if let error = model.errorMessage {
                    errorView(error)
                        .frame(width: play.width, height: play.height)
                        .background(dark)
                        .position(x: play.midX, y: play.midY)
                } else if (model.isLoading && !model.hasLoadedOnce) || model.importing {
                    loading
                        .frame(width: play.width, height: play.height)
                        .background(dark)
                        .position(x: play.midX, y: play.midY)
                }
                if showMenu || layout.freePane != nil {
                    if layout.freePane == nil {
                        Color.black.opacity(0.38).onTapGesture { showMenu = false }
                    }
                    controls
                        .frame(width: max(1, min(380, panel.width-20)), height: max(1, min(510, panel.height-16)))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 25))
                        .overlay(RoundedRectangle(cornerRadius: 25).stroke(.white.opacity(0.14)))
                        .position(x: panel.midX, y: panel.midY)
                } else {
                    handle(layout.play.isEmpty ? play : layout.handleArea, dock: layout.dock)
                }
            }
        }
        .ignoresSafeArea(.container)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            AppDelegate.applyOrientation(model.orientationMode)
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--panel") { showMenu = true }
            #endif
        }
        .onChange(of: phase) { next in
            UIApplication.shared.isIdleTimerDisabled = next == .active
            if next == .active { model.refreshViewport() }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .fileImporter(isPresented: $pick, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { showMenu = false; model.install(url) }
        }
        .alert("导入失败", isPresented: Binding(get: { model.importError != nil }, set: { if !$0 { model.importError = nil } })) {
            Button("好") { model.importError = nil }
        } message: { Text(model.importError ?? "") }
        .alert("离开当前页面？", isPresented: $prompt) {
            Button("取消", role: .cancel) {}
            Button("继续") {
                if resetCache { model.clearBrowserCache() }
                else if let pending { model.open(pending) }
                else { pick = true }
                showMenu = false
            }
        } message: {
            Text(resetCache ? "清除 WebKit 浏览缓存后可能无法断网进入。不会删除存档和导入的文件。" :
                pending == nil ? "请选择可信的离线网页目录。成功导入后将替换当前本地资源。网页端和本地版存档各自独立。" :
                "进行中的对局可能中断，请先确认进度已保存。")
        }
        .tint(mint)
    }

    private func handle(_ area: CGRect, dock: CGRect?) -> some View {
        let layout = model.layout
        let edge = layout.edgeToEdge
        let fraction = !moved && edge ? (layout.pose == .outerLandscape ? 0.51 : 0.24) : ratio
        let onLeft = left && (moved || !edge)
        let natural = CGPoint(x: onLeft ? area.minX+22 : area.maxX-22,
                              y: max(area.minY+25, min(area.maxY-25, area.minY+area.height*fraction)))
        let center = !moved && dock != nil ? CGPoint(x: dock!.midX, y: dock!.midY) : layout.anchor(natural)
        let dragged = offset != .zero
        let x = min(area.maxX-22, max(area.minX+22, center.x + offset.width))
        let y = min(area.maxY-22, max(area.minY+22, center.y + offset.height))
        return Image(systemName: edge ? "ellipsis" : "slider.horizontal.3")
            .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .rotationEffect(.degrees(edge ? 90 : 0))
            .frame(width: edge ? 19 : 31, height: edge ? 36 : 31)
            .background(.black.opacity(edge ? 0.38 : 0.56), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.35)))
            .offset(x: edge && !dragged ? (onLeft ? -11 : 11) : 0)
            .frame(width: 44, height: 44).contentShape(Rectangle())
            .accessibilityLabel("游戏设置").accessibilityAddTraits(.isButton)
            .accessibilityAction { showMenu = true }
            .onTapGesture { showMenu = true }
            .gesture(DragGesture(minimumDistance: 7)
                .updating($offset) { g,state,_ in state = g.translation }
                .onEnded { g in
                    moved = true
                    left = center.x + g.translation.width < area.midX
                    ratio = max(0.04,min(0.96,(center.y+g.translation.height-area.minY)/max(1,area.height)))
                })
            .position(x: dragged ? x : center.x, y: dragged ? y : center.y)
    }

    private var loading: some View {
        VStack(spacing: 15) {
            Text("Kanto Tactics").font(.system(.title, design: .rounded, weight: .bold))
            ProgressView(value: max(0.04, model.loadProgress)).frame(maxWidth: 210)
            Text(model.importing ? "正在导入文件夹" : "正在打开\(model.mode.rawValue)").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func errorView(_ message: String) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark").font(.largeTitle).foregroundStyle(mint)
                Text("暂时无法进入游戏").font(.title2.bold())
                Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("联网重试") { model.open(.site) }.buttonStyle(.borderedProminent).foregroundStyle(dark)
                if model.mode != .cached { Button("尝试浏览缓存") { model.open(.cached) }.buttonStyle(.bordered) }
                if LocalWeb.active != nil { Button("打开本地资源") { model.open(.folder) }.buttonStyle(.bordered) }
                Button("导入离线文件夹") { switchTo(nil) }.frame(minHeight: 44)
            }.padding(24).frame(maxWidth: 400)
        }.frame(maxWidth: .infinity)
    }

    private func switchTo(_ source: WebViewModel.Source?, clear: Bool = false) {
        pending = source
        resetCache = clear
        prompt = true
    }

    private var controls: some View {
        let layout = model.layout
        let pose = layout.pose
        return VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(layout.freePane == nil ? pose.title : "半折双区").font(.headline)
                    Text("\(Int(layout.size.width)) × \(Int(layout.size.height))  ·  \(model.mode.rawValue)  ·  #\(version)")
                        .font(.caption.monospacedDigit()).foregroundStyle(mint)
                }
                Spacer()
                if layout.freePane == nil {
                    Button { showMenu = false } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                            .background(.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("关闭").foregroundStyle(.white)
                } else {
                    Button("换边") { model.alternate.toggle() }.frame(minHeight: 44)
                }
            }.padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 6) {
                        action("重排", "scope") { model.refreshViewport(); showMenu = false }
                        action("重载", "arrow.clockwise") { switchTo(model.mode) }
                        action("官网", "house") { switchTo(.home) }
                        action("归位", "arrow.uturn.backward") { moved = false; showMenu = false }
                    }
                    heading("当前布局缩放  ·  \(Int((layout.zoom*100).rounded()))%")
                    HStack(spacing: 4) {
                        ForEach(pose == .outerLandscape ? [0.0,0.90,0.95,1,1.08] : [0.0,0.82,0.90,1,1.08], id: \.self) { z in
                            option(z == 0 ? "自动" : "\(Int((z*100).rounded()))%", model.preferred(pose) == z) { model.setZoom(z) }
                        }
                    }
                    heading("屏幕方向")
                    HStack(spacing: 5) {
                        ForEach(OrientationMode.allCases, id: \.self) { mode in
                            option(mode == .auto ? "自动" : mode.label, mode == model.orientationMode) { model.orientationMode = mode }
                        }
                    }
                    if pose == .outerPortrait {
                        heading("顶部控件下移")
                        HStack(spacing: 5) {
                            ForEach([0.0,10,24], id: \.self) { pad in
                                option("+\(Int(pad)) pt", model.extra == pad) { model.extra = pad }
                            }
                        }
                    }
                    Divider()
                    heading(model.offline ? "当前无网络" : "游戏来源")
                    HStack(spacing: 6) {
                        action("官方游戏", "globe") { switchTo(.site) }
                        action("尝试缓存", "clock.arrow.circlepath") { switchTo(.cached) }
                        if LocalWeb.active != nil { action("本地", "internaldrive") { switchTo(.folder) } }
                        action("导入", "folder.badge.plus") { switchTo(nil) }
                    }
                    Text("首次进入官方游戏需要联网。断网时优先尝试浏览缓存，可能缺少关卡或素材。完整离线需导入含 index.html 的可信文件夹。")
                        .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("清除浏览缓存") { switchTo(.site, clear: true) }.font(.footnote).frame(minHeight: 44)
                }.padding(15)
            }
        }
    }

    private func heading(_ value: String) -> some View {
        Text(value).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
    }

    private func option(_ text: String, _ chosen: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(text).font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(chosen ? dark : Color.white)
                .background(chosen ? mint : .white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
        }
    }

    private func action(_ name: String, _ symbol: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(mint)
                Text(name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, minHeight: 58)
                .foregroundStyle(.white).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
        }
    }
}
