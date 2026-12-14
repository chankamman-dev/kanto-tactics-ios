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
                            precondition(layout.pose == pose && safe.contains(layout.controls))
                            precondition(!layout.controls.intersects(cam))
                            precondition(layout.edgeToEdge == (pose.compact && fold.isEmpty))
                            if layout.edgeToEdge {
                                precondition(layout.play == bounds)
                            } else { precondition(layout.play == layout.controls) }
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
        // Regressions from both the 466 x 678 simulator and the taller device screenshots.
        for height in [678.0,692.0] {
            for portrait in [false,true] {
                let size = portrait ? CGSize(width: 466,height: height) : CGSize(width: height,height: 466)
                let bounds = CGRect(origin: .zero,size: size)
                for right in [true,false] {
                    let x = right ? size.width-84 : 0
                    let y = right && !portrait ? size.height-124 : 0
                    let safe = CGRect(x: right ? 0 : 84,y: 0,width: size.width-84,height: size.height-34)
                    let camera = CGRect(x: x,y: y,width: 84,height: 124)
                    for zoom in [0.0,0.82,0.9,1.0,1.08] {
                        for extra in [0.0,10.0,24.0] {
                            let result = DuoLayout(size: size,safe: safe,cameras:[camera],extraTop:extra,preferred:zoom)
                            precondition(result.play == bounds && result.controls == result.controls.intersection(safe))
                            precondition(result.home == 34 && result.occlusions == [camera])
                            precondition(result.dock == nil && result.viewportScript.contains("\"edge\":true"))
                            for x in [22.0,size.width-22] {
                                for y in [result.top+24,size.height/2,size.height-58] {
                                    let c = result.anchor(CGPoint(x:x,y:y))
                                    precondition(!camera.intersects(CGRect(x:c.x-22,y:c.y-22,width:44,height:44)))
                                    let css = CGPoint(x:c.x/result.zoom,y:c.y/result.zoom)
                                    precondition(hypot(css.x*result.zoom-c.x,css.y*result.zoom-c.y) < 0.001)
                                }
                            }
                            count += 1
                        }
                    }
                }
            }
        }
        print("Validated \(count) layout combinations.")
    }
}
