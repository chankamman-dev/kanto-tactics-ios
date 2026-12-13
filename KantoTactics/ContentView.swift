import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var viewModel = WebViewModel()
    @State private var showMenu = false

    private let backgroundColor = Color(red: 0.06, green: 0.08, blue: 0.14)

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            GameWebView(viewModel: viewModel)
                .ignoresSafeArea()

            if viewModel.isLoading && !viewModel.hasLoadedOnce {
                loadingOverlay
            }

            if let errorMessage = viewModel.errorMessage {
                errorOverlay(message: errorMessage)
            }

            floatingToolbar
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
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

    private var floatingToolbar: some View {
        VStack {
            HStack {
                if showMenu {
                    HStack(spacing: 10) {
                        Button {
                            viewModel.reload()
                            withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                        } label: {
                            Label("刷新", systemImage: "arrow.clockwise")
                                .font(.caption.bold())
                        }

                        Divider().frame(height: 16).background(Color.white.opacity(0.3))

                        Button {
                            viewModel.goHome()
                            withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                        } label: {
                            Label("主页", systemImage: "house")
                                .font(.caption.bold())
                        }

                        Divider().frame(height: 16).background(Color.white.opacity(0.3))

                        Button {
                            viewModel.clearCacheAndReload()
                            withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                        } label: {
                            Label("清缓存", systemImage: "trash")
                                .font(.caption.bold())
                        }

                        Divider().frame(height: 16).background(Color.white.opacity(0.3))

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showMenu = false }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.bold())
                        }
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .shadow(radius: 4)
                } else {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showMenu = true }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 30, height: 30)
                            .background(Color.black.opacity(0.35))
                            .clipShape(Circle())
                    }
                }

                Spacer()
            }
            .padding(.top, 10)
            .padding(.leading, 12)

            Spacer()
        }
    }
}
