import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var viewModel = WebViewModel()
    @State private var showMenu = false

    // Draggable edge-snapping floating trigger state (persisted across launches, defaults below top-right menu gear)
    @AppStorage("kt_fab_on_left") private var fabOnLeft: Bool = false
    @AppStorage("kt_fab_y_ratio") private var fabYRatio: Double = 0.27
    @GestureState private var dragTranslation: CGSize = .zero

    private let backgroundColor = Color(red: 0.06, green: 0.08, blue: 0.14)
    private let zoomOptions: [(label: String, value: Double)] = [
        ("88%", 0.88),
        ("94%", 0.94),
        ("100%", 1.0),
        ("108%", 1.08)
    ]
    private let outerTopPadOptions: [(label: String, value: Double)] = [
        ("0pt", 0.0),
        ("+10pt", 10.0),
        ("+24pt", 24.0)
    ]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                backgroundColor
                    .ignoresSafeArea()

                webViewLayer

                if viewModel.isLoading && !viewModel.hasLoadedOnce {
                    loadingOverlay
                }

                if let errorMessage = viewModel.errorMessage {
                    errorOverlay(message: errorMessage)
                }

                floatingControls(in: proxy)
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                AppDelegate.applyOrientation(viewModel.orientationMode)
                viewModel.updateGeometry(
                    size: proxy.size,
                    safeArea: proxy.safeAreaInsets,
                    horizontalSizeClass: horizontalSizeClass
                )
            }
            .onChange(of: proxy.size) { newSize in
                viewModel.updateGeometry(
                    size: newSize,
                    safeArea: proxy.safeAreaInsets,
                    horizontalSizeClass: horizontalSizeClass
                )
            }
            .onChange(of: horizontalSizeClass) { newClass in
                viewModel.updateGeometry(
                    size: proxy.size,
                    safeArea: proxy.safeAreaInsets,
                    horizontalSizeClass: newClass
                )
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    @ViewBuilder
    private var webViewLayer: some View {
        if viewModel.safeAreaMode == .immersive {
            GameWebView(viewModel: viewModel)
                .ignoresSafeArea()
        } else {
            GameWebView(viewModel: viewModel)
        }
    }

    private var loadingOverlay: some View {
        ZStack {
            backgroundColor.ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Kanto Tactics")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                ProgressView(value: max(viewModel.loadProgress, 0.08), total: 1.0)
                    .progressViewStyle(.linear)
                    .tint(.red)
                    .frame(width: 240)

                Text("正在连接游戏服务器...")
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.7))
            }
        }
    }

    private func errorOverlay(message: String) -> some View {
        ZStack {
            backgroundColor.opacity(0.95).ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 40))
                    .foregroundColor(.orange)

                Text("加载失败")
                    .font(.title2.bold())
                    .foregroundColor(.white)

                Text(message)
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                HStack(spacing: 14) {
                    Button {
                        viewModel.reload()
                    } label: {
                        Label("重新加载", systemImage: "arrow.clockwise")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Color.red)
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }

                    Button {
                        viewModel.goHome()
                    } label: {
                        Label("返回主页", systemImage: "house")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.15))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func floatingControls(in proxy: GeometryProxy) -> some View {
        let w = max(proxy.size.width, 1)
        let h = max(proxy.size.height, 1)
        let minY: CGFloat = 78
        let maxY: CGFloat = max(minY, h - 88)
        let baseX: CGFloat = fabOnLeft ? 18 : (w - 18)
        let baseY: CGFloat = min(max(CGFloat(fabYRatio) * h, minY), maxY)

        let liveX = min(max(baseX + dragTranslation.width, 18), w - 18)
        let liveY = min(max(baseY + dragTranslation.height, minY), maxY)

        let dragGesture = DragGesture(minimumDistance: 6)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                let finalX = baseX + value.translation.width
                let finalY = min(max(baseY + value.translation.height, minY), maxY)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    fabOnLeft = (finalX < w * 0.5)
                    fabYRatio = Double(finalY / h)
                }
            }

        return ZStack {
            if showMenu {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                    }

                settingsPanel
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: fabOnLeft ? .topLeading : .topTrailing
                    )
                    .padding(.top, 14)
                    .padding(.horizontal, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            } else {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .background(Color.black.opacity(0.42))
                    .clipShape(Circle())
                    .overlay(
                        Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8)
                    )
                    .contentShape(Circle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { showMenu = true }
                    }
                    .gesture(dragGesture)
                    .position(x: liveX, y: liveY)
            }
        }
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("iPhone Duo 折叠适配 v1.3")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                    Text("\(viewModel.displayState.label) · \(Int(viewModel.currentWindowSize.width))×\(Int(viewModel.currentWindowSize.height))（悬浮球可拖动）")
                        .font(.caption2)
                        .foregroundColor(.cyan.opacity(0.9))
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.7))
                }
            }

            HStack(spacing: 8) {
                quickActionButton("刷新", icon: "arrow.clockwise") {
                    viewModel.reload()
                    showMenu = false
                }
                quickActionButton("居中棋盘", icon: "scope") {
                    viewModel.scheduleViewportReflow()
                    showMenu = false
                }
                quickActionButton("主页", icon: "house") {
                    viewModel.goHome()
                    showMenu = false
                }
                quickActionButton("清缓存", icon: "trash") {
                    viewModel.clearCacheAndReload()
                    showMenu = false
                }
            }

            Divider().background(Color.white.opacity(0.2))

            VStack(alignment: .leading, spacing: 5) {
                Text("当前屏幕缩放（外屏 / 内屏独立记忆）")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
                HStack(spacing: 6) {
                    ForEach(zoomOptions, id: \.value) { option in
                        let selected = abs(viewModel.activePageZoom - option.value) < 0.01
                        Button {
                            viewModel.activePageZoom = option.value
                        } label: {
                            Text(option.label)
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(selected ? Color.red : Color.white.opacity(0.12))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("外屏竖屏顶部留白（避开前摄挖孔）")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
                HStack(spacing: 6) {
                    ForEach(outerTopPadOptions, id: \.value) { option in
                        let selected = abs(viewModel.outerTopExtraPadding - option.value) < 0.5
                        Button {
                            viewModel.outerTopExtraPadding = option.value
                        } label: {
                            Text(option.label)
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(selected ? Color.red : Color.white.opacity(0.12))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("挖孔 / 安全区模式")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
                HStack(spacing: 6) {
                    ForEach(SafeAreaMode.allCases, id: \.self) { mode in
                        let selected = viewModel.safeAreaMode == mode
                        Button {
                            viewModel.safeAreaMode = mode
                        } label: {
                            Text(mode.label)
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(selected ? Color.red : Color.white.opacity(0.12))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("屏幕方向")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
                HStack(spacing: 6) {
                    ForEach(OrientationMode.allCases, id: \.self) { mode in
                        let selected = viewModel.orientationMode == mode
                        Button {
                            viewModel.orientationMode = mode
                        } label: {
                            Text(mode.label)
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(selected ? Color.red : Color.white.opacity(0.12))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 292)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.58))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
        )
        .shadow(radius: 12)
    }

    private func quickActionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.caption2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }
}
