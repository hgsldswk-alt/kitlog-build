import UIKit
import KitCore

enum Demo {
    static func kit(count: Int = 6) -> Kit {
        let hull = s("船壳")
        let deck = s("甲板")
        var kit = Kit(name: s("北岬号 · 港口拖船"), scale: "1:72", focus: hull)
        kit.isExample = true
        let notes = ["试合两片船壳，标出接缝", "补平接缝，水磨至平整", "铺设甲板，预留缆桩孔", "遮盖后喷第一层海绿", "压出防滑纹，安装护栏", "描好水线，薄喷消光层"]
        let parts = [hull, hull, deck, hull, deck, hull]
        let lengths: [Double] = [118, 119, 86, 120, 87, 121.5]
        let times = [20, 35, 25, 40, 30, 15]
        let anchor = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-3600)
        for i in 0..<count {
            let entry = Entry(part: parts[i], date: anchor.addingTimeInterval(Double(i - count) * 86400),
                              photo: drawing(i), memo: s(notes[i]),
                              next: i == count - 1 ? s("给船尾装上两只缆桩") : nil, minutes: times[i],
                              paint: i >= 3 ? s("海绿 3 份，浅灰 1 份") : "", mm: lengths[i])
            kit.save(entry)
        }
        kit.focus = hull
        kit.steps = [Step(s("试合"), done: true), Step(s("接缝处理"), done: true),
                     Step(s("划水线"), done: count >= 6), Step(s("安装缆桩"))]
        return kit
    }

    static func drawing(_ phase: Int) -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 960, height: 680)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let g = context.cgContext
            func ink(_ rgb: Int) -> UIColor {
                UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                        blue: CGFloat(rgb & 255) / 255, alpha: 1)
            }
            func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int, _ radius: CGFloat = 0) {
                ink(color).setFill()
                UIBezierPath(roundedRect: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)), cornerRadius: radius).fill()
            }
            func polygon(_ points: [CGPoint], _ color: Int) {
                g.beginPath()
                g.addLines(between: points)
                g.closePath()
                g.setFillColor(ink(color).cgColor)
                g.fillPath()
            }
            func p(_ x: Int, _ y: Int) -> CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
            func disc(_ x: Int, _ y: Int, _ r: Int, _ c: Int) {
                g.setFillColor(ink(c).cgColor)
                g.fillEllipse(in: CGRect(x: CGFloat(x-r), y: CGFloat(y-r), width: CGFloat(r*2), height: CGFloat(r*2)))
            }
            rect(0, 0, 960, 680, 0x173f43)
            for i in 0...24 { rect(40*i, 0, i % 4 == 0 ? 2 : 1, 680, 0x2B5053) }
            for i in 0...17 { rect(0, 40*i, 960, i % 4 == 0 ? 2 : 1, 0x2B5053) }
            for i in 1..<48 { rect(20*i, 629, 2, i % 5 == 0 ? 23 : 10, 0x87A3A0) }
            let white = 0xF7EED7, metal = 0xC1CBC7, dark = 0x122D34, amber = 0xF0A749
            let main = phase >= 3 ? 0x459995 : metal
            if phase == 2 || phase == 4 {
                let path = UIBezierPath()
                path.move(to: p(84, 340))
                path.addQuadCurve(to: p(403, 202), controlPoint: p(210, 202))
                path.addLine(to: p(792, 202))
                path.addCurve(to: p(792, 478), controlPoint1: p(900, 202), controlPoint2: p(900, 478))
                path.addLine(to: p(403, 478))
                path.addQuadCurve(to: p(84, 340), controlPoint: p(210, 478))
                ink(phase == 4 ? 0xCA995C : metal).setFill()
                path.fill()
                path.lineWidth = 12
                ink(white).setStroke()
                path.stroke()
                if phase == 4 {
                    for i in 0...12 { rect(299, 219+i*20, 498, 2, 0x996431) }
                }
                for x in [240, 680, 786] {
                    for y in [282, 398] { disc(x, y, 21, dark); disc(x, y, 10, main) }
                }
                rect(346, 258, 224, 164, dark, 24)
                rect(362, 274, 192, 132, white, 12)
                return
            }
            rect(161, 502, 628, 15, 0x102D31, 7)
            polygon([p(60, 324), p(225, 347), p(846, 347), p(877, 375), p(829, 455),
                     p(748, 499), p(224, 499), p(137, 449)], main)
            polygon([p(152, 451), p(829, 451), p(749, 499), p(224, 499)], phase == 5 ? 0xDE663A : 0x8B9D9A)
            if phase == 5 { rect(152, 436, 681, 12, white) }
            if phase > 0 {
                rect(205, 338, 641, 16, dark, 7)
                rect(321, 276, 339, 62, white, 6)
                rect(528, 182, 70, 116, phase >= 3 ? amber : metal, 7)
                rect(522, 165, 82, 28, dark, 5)
                rect(345, 195, 174, 90, white, 8)
                rect(329, 179, 205, 20, main, 5)
                for x in [358, 410, 462] { rect(x, 209, 44, 53, dark, 5) }
                rect(416, 80, 10, 99, white)
                rect(370, 119, 98, 7, white)
                disc(421, 80, 10, amber)
                for x in [270, 386, 502, 618, 734] {
                    disc(x, 373, 43, dark); disc(x, 373, 22, main)
                }
            }
            if phase == 5 {
                for x in [689, 733, 777, 821] { rect(x, 288, 5, 51, white) }
                rect(689, 286, 137, 6, white)
                rect(185, 278, 13, 56, amber)
                rect(162, 279, 57, 9, amber)
                polygon([p(428, 83), p(495, 98), p(428, 112)], 0xEF7D47)
            }
        }
        return image.jpegData(compressionQuality: 0.91)
    }
}
