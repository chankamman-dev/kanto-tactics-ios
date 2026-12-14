import Foundation
import CoreGraphics

enum Pose: String, CaseIterable {
    case outerPortrait, outerLandscape, innerPortrait, innerLandscape

    init(_ size: CGSize) {
        let compact = min(size.width, size.height) < 550
        if size.width > size.height { self = compact ? .outerLandscape : .innerLandscape }
        else { self = compact ? .outerPortrait : .innerPortrait }
    }

    var compact: Bool { self == .outerPortrait || self == .outerLandscape }

    var title: String {
        switch self {
        case .outerPortrait: return "外屏竖向"
        case .outerLandscape: return "外屏横向"
        case .innerPortrait: return "内屏竖向"
        case .innerLandscape: return "内屏横向"
        }
    }
}

struct DuoLayout: Equatable {
    let size: CGSize
    let play: CGRect
    let controls: CGRect
    let edgeToEdge: Bool
    let occlusions: [CGRect]
    let home: CGFloat
    let top: CGFloat
    let freePane: CGRect?
    let dock: CGRect?
    let pose: Pose
    let zoom: CGFloat

    static let empty = DuoLayout(size: .zero, safe: .zero)

    init(size: CGSize, safe: CGRect, cameras: [CGRect] = [], folds: [CGRect] = [],
         alternate: Bool = false, extraTop: CGFloat = 0, preferred: CGFloat = 0) {
        self.size = size
        pose = Pose(size)
        let window = CGRect(origin: .zero, size: size)
        let visible = cameras.map { $0.intersection(window) }.filter { !$0.isNull && !$0.isEmpty }
        occlusions = visible
        edgeToEdge = pose.compact && !folds.contains(where: { $0.intersects(window) })
        let corner = visible.contains { $0.minX >= window.midX || $0.maxX <= window.midX }
        let homeInset = max(0,window.maxY - safe.maxY)
        home = edgeToEdge ? (corner ? min(34,homeInset) : homeInset) : 0
        top = edgeToEdge ? (corner ? 0 : max(0, safe.minY)) + (pose == .outerPortrait ? extraTop : 0) : 0
        var area = safe
        for camera in visible {
            let cut = area.intersection(camera.insetBy(dx: -1, dy: -1))
            guard !cut.isNull, !cut.isEmpty else { continue }
            let options = [
                CGRect(x: area.minX, y: cut.maxY, width: area.width, height: area.maxY - cut.maxY),
                CGRect(x: area.minX, y: area.minY, width: area.width, height: cut.minY - area.minY),
                CGRect(x: cut.maxX, y: area.minY, width: area.maxX - cut.maxX, height: area.height),
                CGRect(x: area.minX, y: area.minY, width: cut.minX - area.minX, height: area.height)
            ]
            if let best = options.filter({ min($0.width, $0.height) >= 120 })
                .max(by: { $0.width * $0.height < $1.width * $1.height }) { area = best }
        }
        if pose == .outerPortrait && area.height - extraTop > 340 {
            area.origin.y += extraTop
            area.size.height -= extraTop
        }
        var spare: CGRect?
        for fold in folds {
            let cut = area.intersection(fold.insetBy(dx: -5, dy: -5))
            guard !cut.isNull, !cut.isEmpty else { continue }
            var a = area, b = area
            if fold.height > fold.width {
                a.size.width = cut.minX - area.minX
                b.origin.x = cut.maxX
                b.size.width = area.maxX - cut.maxX
            } else {
                a.size.height = cut.minY - area.minY
                b.origin.y = cut.maxY
                b.size.height = area.maxY - cut.maxY
            }
            if min(a.width, a.height, b.width, b.height) >= 220 {
                area = alternate ? b : a
                spare = alternate ? a : b
            } else {
                area = a.width * a.height > b.width * b.height ? a : b
            }
            break
        }
        controls = area
        // A corner camera constrains buttons, never the field of view of the board.
        play = edgeToEdge ? window : area
        freePane = spare
        // Only the non-immersive layouts can have unused margins.
        var anchor: CGRect?
        let positions = [
            CGPoint(x: area.maxX - 44, y: area.minY - 46),
            CGPoint(x: area.minX, y: area.minY - 46),
            CGPoint(x: area.maxX + 2, y: area.midY - 22),
            CGPoint(x: area.minX - 46, y: area.midY - 22)
        ]
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
        for origin in positions where spare == nil && !edgeToEdge {
            let slot = CGRect(origin: origin, size: CGSize(width: 44, height: 44))
            if bounds.contains(slot) && !(cameras + folds).contains(where: { $0.insetBy(dx: -4, dy: -4).intersects(slot) }) {
                anchor = slot
                break
            }
        }
        dock = anchor
        let portrait = play.width <= play.height
        let fit = min(1, play.width / (portrait ? 365 : 615), play.height / (portrait ? 630 : 424))
        let desired = preferred > 0 ? min(1.12, max(0.75, preferred)) : max(0.70, floor(fit * 100) / 100)
        // At 82% the outer landscape page crosses the site's desktop breakpoint.
        zoom = pose == .outerLandscape && edgeToEdge ? max(0.90, desired) : desired
    }

    // CSS pixels, measured in the untransformed WebView. The same values are used
    // for the initial navigation, zoom, fold, and left-to-right landscape changes.
    var viewportScript: String {
        let regions = occlusions.map { r in
            [(r.minX - play.minX)/zoom, (r.minY - play.minY)/zoom,
             (r.maxX - play.minX)/zoom, (r.maxY - play.minY)/zoom].map { Double($0) }
        }
        let values: [String: Any] = ["edge": edgeToEdge, "cuts": regions,
            "top": Double(top/zoom), "bottom": Double(home/zoom), "pose": pose.rawValue]
        guard let bytes = try? JSONSerialization.data(withJSONObject: values) else { return "false" }
        return "window.__ktMetrics=\(String(decoding: bytes, as: UTF8.self));window.__duoResize?.(window.__ktMetrics);true"
    }

    var handleArea: CGRect {
        guard edgeToEdge else { return controls }
        return CGRect(x: 0, y: top, width: size.width, height: max(0, size.height-top-home))
    }
    func anchor(_ point: CGPoint) -> CGPoint {
        guard edgeToEdge else { return point }
        let area = handleArea
        var center = point
        for cut in occlusions {
            let avoid = cut.insetBy(dx: -24, dy: -24)
            if avoid.contains(center) {
                let options = [avoid.minY, avoid.maxY].filter { $0 >= area.minY+22 && $0 <= area.maxY-22 }
                if let y = options.min(by: { abs($0-point.y) < abs($1-point.y) }) {
                    center.y = y
                } else {
                    center.x = point.x < area.midX ? area.maxX-22 : area.minX+22
                }
            }
        }
        return center
    }
}
