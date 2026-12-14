#if targetEnvironment(simulator)
import WebKit
import Network

// Diagnostic-only. No test content or probe code is included in the device executable.
@MainActor enum Probe {
    static let args = ProcessInfo.processInfo.arguments
    static let blocked = args.contains("--blocked")
    static let fixture = args.contains("--fixture")
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static func prepare(_ config: WKWebViewConfiguration) {
        if blocked || fixture, #available(iOS 17.0, *) {
            let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: 9)
            let proxy = ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: nil)
            config.websiteDataStore.proxyConfigurations = [proxy]
        }
        if fixture {
            do {
                let test = documents.appendingPathComponent("fixture")
                if LocalWeb.active == nil {
                    let id = try LocalWeb.install(from: test)
                    UserDefaults.standard.set(id, forKey: "kt_folder")
                }
                let root = try XCTRoot()
                precondition(LocalScheme.path(URL(string:"ktlocal://game/%2E%2E/secret")!, in: root) == nil)
                precondition(LocalScheme.path(URL(string:"ktlocal://other/main.js")!, in: root) == nil)
            } catch { print("Fixture error \(error)") }
        }
    }
    private static func XCTRoot() throws -> URL {
        guard let root = LocalWeb.active else { throw LocalWeb.Failure.missing }
        return root
    }

    static func observe(_ surface: GameSurface) {
        guard args.contains("--probe") else { return }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak surface] timer in
            DispatchQueue.main.async {
                guard let host = surface, let model = host.model else { return }
                let file = documents.appendingPathComponent("rotate.txt")
                if let value = try? String(contentsOf: file, encoding: .utf8),
                   let mode = OrientationMode(rawValue: value.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    try? FileManager.default.removeItem(at: file)
                    model.orientationMode = mode
                }
                let l = model.layout
                let js = """
                (() => {
                  const root=document.documentElement;
                  const rect=s=>{const r=document.querySelector(s)?.getBoundingClientRect();return r?[r.x,r.y,r.width,r.height].map(Math.round):null};
                  if(!window.__testToken)window.__testToken=String(Math.random()).slice(2);
                  if(!window.__probeNet && location.protocol==='https:'){
                    window.__probeNet='pending';
                    fetch('/?connectivity='+Date.now(),{cache:'no-store'}).then(()=>window.__probeNet='up',()=>window.__probeNet='down')
                  }
                  return JSON.stringify({w:innerWidth,h:innerHeight,resize:!!window.__duoResize,session:window.__testToken,
                    stage:root.dataset.layout,edge:root.dataset.duoEdge,net:window.__probeNet,hub:rect('.hub'),scene:rect('.scene'),shop:rect('.shop'),gear:rect('.gear'),
                    hubGear:rect('.hub-gear'),cuts:window.__ktMetrics?.cuts,
                    start:rect('.ahk3-slot'),buttons:document.querySelectorAll('button').length,
                    fixture:root.dataset.ready,localCount:root.dataset.count,taps:root.dataset.taps});
                })()
                """
                host.web.evaluateJavaScript(js) { value, _ in
                    let f = host.web.frame
                    let status: [String:Any] = ["window":[Int(l.size.width),Int(l.size.height)],"pose":l.pose.rawValue,
                        "web":[f.minX,f.minY,f.width,f.height].map { Int($0.rounded()) },
                        "z":l.zoom, "rect":[l.play.minX,l.play.minY,l.play.width,l.play.height],
                        "fold":l.freePane != nil,"loading":model.isLoading,"failed":model.errorMessage != nil,
                        "source":model.mode.rawValue,"page":value as? String ?? "{}"]
                    if let bytes = try? JSONSerialization.data(withJSONObject: status) {
                        try? bytes.write(to: documents.appendingPathComponent("status.json"), options: .atomic)
                    }
                }
            }
        }
    }
}
#endif
