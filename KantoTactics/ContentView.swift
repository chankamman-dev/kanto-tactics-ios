import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var viewModel = WebViewModel()
    @State private var showMenu = false

    private let backgroundColor = Color(red: 0.06, green: 0.08, blue: 0.14)
    private let zoomOptions: [(label: String, value: Double)] = [
        ("85%", 0.85),
        ("92%", 0.92),
        ("100%", 1.0),
        ("110%", 1.1)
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

                floatingControls
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                AppDelegate.applyOrientation(viewModel.orientationMode)
                viewModel.updateGeometry(size: proxy.size, horizontalSizeClass: horizontalSizeClass)
            }
            .onChange(of: proxy.size) { newSize in
                viewModel.updateGeometry(size: newSize, horizontalSizeClass: horizontalSizeClass)
            }
            .onChange(of: horizontalSizeClass) { newClass in
                viewModel.updateGeometry(size: proxy.size, horizontalSizeClass: newClass)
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

    private var floatingControls: some View {
        ZStack(alignment: .topTrailing) {
            if showMenu {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                    }

                settingsPanel
                    .padding(.top, 10)
                    .padding(.trailing, 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .topTrailing)))
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showMenu = true }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.82))
                        .frame(width: 30, height: 30)
                        .background(Color.black.opacity(0.38))
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                        )
                }
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("iPhone Duo 折叠适配")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                    Text("\(viewModel.displayState.label) · \(Int(viewModel.currentWindowSize.width))×\(Int(viewModel.currentWindowSize.height))")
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

            // Quick actions
            HStack(spacing: 8) {
                quickActionButton("刷新", icon: "arrow.clockwise") {
                    viewModel.reload()
                    showMenu = false
                }
                quickActionButton("重排画面", icon: "arrow.up.left.and.arrow.down.right") {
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

            // Independent per-screen zoom (Outer vs Inner remembered separately!)
            VStack(alignment: .leading, spacing: 6) {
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

            // Safe area / cutout mode
            VStack(alignment: .leading, spacing: 6) {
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

            // Orientation control
            VStack(alignment: .leading, spacing: 6) {
                Text("屏幕方向（推荐全方向自适应）")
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
        .frame(width: 288)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.55))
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
