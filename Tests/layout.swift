import Foundation

@main enum Test {
    static func main() {
        var count = 0
        for (w,h,pose) in [(466,678,Pose.outerPortrait),(678,466,.outerLandscape),
                          (669,951,.innerPortrait),(951,669,.innerLandscape),
                          (626,890,.innerPortrait),(890,626,.innerLandscape),(330,640,.outerPortrait)] {
            let size = CGSize(width: w, height: h)
            let bounds = CGRect(origin: .zero, size: size)
            for side in [false, true] {
                let safe = bounds.insetBy(dx: side ? 15 : 0, dy: side ? 0 : 16)
                let cam = CGRect(x: side ? CGFloat(w - 40) : 0, y: 10, width: 40, height: 36)
                let folds: [[CGRect]] = w < 600 || h < 600 ? [[]] : [[],[CGRect(x: bounds.midX - 20, y: 0, width: 40, height: bounds.height)],[CGRect(x: 0, y: bounds.midY - 20, width: bounds.width, height: 40)]]
                for fold in folds {
                    for alt in [false,true] {
                        for z in [0.0,0.82,0.94,1.0,1.08] {
                            let layout = DuoLayout(size: size, safe: safe, cameras: [cam], folds: fold, alternate: alt, preferred: z)
                            precondition(layout.pose == pose && safe.contains(layout.play))
                            precondition(!layout.play.intersects(cam))
                            precondition(!fold.contains(where: { $0.intersects(layout.play) }))
                            if let dock = layout.dock { precondition(!dock.intersects(cam) && !dock.intersects(layout.play)) }
                            if let pane = layout.freePane { precondition(!pane.intersects(layout.play)) }
                            precondition(layout.zoom >= 0.70 && layout.zoom <= 1.12)
                            count += 1
                        }
                    }
                }
            }
        }
        print("Validated \(count) layout combinations.")
    }
}
