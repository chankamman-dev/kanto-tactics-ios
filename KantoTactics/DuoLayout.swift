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
    let freePane: CGRect?
    let dock: CGRect?
    let pose: Pose
    let zoom: CGFloat

    static let empty = DuoLayout(size: .zero, safe: .zero)

    init(size: CGSize, safe: CGRect, cameras: [CGRect] = [], folds: [CGRect] = [],
         alternate: Bool = false, extraTop: CGFloat = 0, preferred: CGFloat = 0) {
        self.size = size
        pose = Pose(size)
        var area = safe
        for camera in cameras {
            let cut = area.intersection(camera.insetBy(dx: -3, dy: -3))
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
        play = area
        freePane = spare
        // Locate the settings control outside the board whenever the camera margin allows it.
        var anchor: CGRect?
        let positions = [
            CGPoint(x: area.maxX - 44, y: area.minY - 46),
            CGPoint(x: area.minX, y: area.minY - 46),
            CGPoint(x: area.maxX + 2, y: area.midY - 22),
            CGPoint(x: area.minX - 46, y: area.midY - 22)
        ]
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
        for origin in positions where spare == nil {
            let slot = CGRect(origin: origin, size: CGSize(width: 44, height: 44))
            if bounds.contains(slot) && !(cameras + folds).contains(where: { $0.insetBy(dx: -4, dy: -4).intersects(slot) }) {
                anchor = slot
                break
            }
        }
        dock = anchor
        let portrait = area.width <= area.height
        let fit = min(1, area.width / (portrait ? 365 : 615), area.height / (portrait ? 630 : 424))
        zoom = preferred > 0 ? min(1.12, max(0.75, preferred)) : max(0.70, floor(fit * 100) / 100)
    }
}
