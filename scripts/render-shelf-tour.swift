// Render the README illustration from MBAR's preset definitions. See docs/images/README.md.
import AppKit
import Foundation

private typealias C = NSColor
private let width = 1320, height = 240, period = 64
private let tau = 2.0 * Double.pi
private func color(_ rgb: Int) -> C {
    C(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
private extension ShelfTint {
    var rgb: C { C(srgbRed: red, green: green, blue: blue, alpha: 1) }
}

private struct Scene {
    let name: String
    let preset: ShelfAppearancePreset
    let palette: [C]
    let dark: Bool

    init(_ id: String, _ title: String, _ colors: [Int], dark: Bool = true) {
        name = title
        preset = ShelfAppearancePreset.builtIns.first { $0.id == id }!
        palette = colors.map(color)
        self.dark = dark
    }

    var ink: C { preset.appearance.iconTreatment == .custom ? preset.appearance.iconTint.rgb : .white }
}

private let scenes = [
    Scene("midnight", "Nightfall", [0x091b30,0x124360,0x52b7bb,0x327d91,0x235a75,0x12384e,0x0b293f,0xa8f3db]),
    Scene("linen", "Linen", [0xfff3d8,0xffdcad,0xecac77,0xf3bf90,0xe6a16f,0xc57956,0x904e3f,0xfff8d9], dark: false),
    Scene("dusk", "Dusk", [0x271b49,0x86466c,0xff9b83,0xb06285,0x804a79,0x50365e,0x322449,0xffcfab]),
    Scene("mono-glass", "Mono", [0x121824,0x363f53,0x97a5b9,0x68778e,0x46556c,0x2a374b,0x162233,0xe2eaff])
]

private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ radius: Double) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius)
}
private func disk(_ x: Double, _ y: Double, _ radius: Double) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2))
}
private func draw(_ path: NSBezierPath, _ c: C, stroke: Double = 0) {
    c.set()
    if stroke > 0 {
        path.lineWidth = stroke
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    } else { path.fill() }
}
private func line(_ points: [(Double, Double)], _ c: C, _ thickness: Double) {
    let p = NSBezierPath()
    for (i, xy) in points.enumerated() {
        let pt = CGPoint(x: xy.0, y: xy.1)
        if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
    }
    draw(p, c, stroke: thickness)
}
private func transformed(_ x: Double, _ y: Double, angle: Double = 0, scale: Double = 1, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let matrix = NSAffineTransform()
    matrix.translateX(by: x, yBy: y)
    matrix.rotate(byRadians: angle)
    matrix.scale(by: scale)
    matrix.concat()
    body()
}
private func glint(_ x: Double, _ y: Double, _ radius: Double, _ c: C) {
    transformed(x, y, scale: radius) {
        let star = NSBezierPath()
        star.move(to: .init(x: 0, y: 1))
        for (a,b) in [(0.76,0.0),(0.0,-1.0),(-0.76,0.0),(0.0,1.0)] {
            star.curve(to: CGPoint(x:a, y:b), controlPoint1: .zero, controlPoint2: .zero)
        }
        draw(star, c)
    }
}

// Original line drawings, kept in a fixed order so palette changes are easy to compare.
private func glyph(_ i: Int, ink: C, phase: Double) {
    let w = 3.8
    switch i {
    case 0:
        draw(box(-13,-17,26,21,5),ink,stroke:3.2)
        let p = NSBezierPath()
        p.move(to: .init(x: -7, y: 4))
        p.line(to: .init(x: -7,y:12))
        p.appendArc(withCenter:.init(x:1,y:12),radius:8,startAngle:180,endAngle:0,clockwise:true)
        p.line(to:.init(x:9,y:10))
        draw(p,ink,stroke:3.2)
    case 1:
        transformed(0,0,angle:-phase/8) {
            let p = NSBezierPath()
            for k in 0..<8 {
                for (a,r) in [(-0.5,14.0),(-0.24,14),(-0.15,19),(0.15,19),(0.24,14)] {
                    let t = (Double(k)+a)*tau/8
                    let v = CGPoint(x:r*cos(t),y:r*sin(t))
                    if p.isEmpty { p.move(to:v) } else { p.line(to:v) }
                }
            }
            p.close()
            draw(p,ink,stroke:3)
            draw(disk(0,0,6),ink,stroke:3)
        }
    case 2:
        draw(disk(14,0,8),ink,stroke:w)
        let cup = NSBezierPath()
        cup.move(to: .init(x:-18,y:9))
        cup.line(to: .init(x:14,y:9))
        cup.curve(to: .init(x:-2,y:-13),controlPoint1:.init(x:14,y:-7),controlPoint2:.init(x:10,y:-13))
        cup.curve(to:.init(x:-18,y:9),controlPoint1:.init(x:-14,y:-13),controlPoint2:.init(x:-18,y:-7))
        draw(cup,ink)
        line([(-18,-18),(15,-18)],ink,3.5)
        for k in [-1,0,1] {
            let x = Double(k*8)-2
            let v = sin(phase+Double(k)*2)
            line([(x,15),(x+1.5*v,20+2*v)],ink,2.8)
        }
    case 3:
        for k in -3...3 {
            let v = Double(k)
            let h = 7+(1-abs(v)/4)*(22+15*sin(phase*2+v*1.4))
            draw(box(v*6.8-2.2,-h/2,4.4,h,2.2), ink)
        }
    case 4:
        let p = NSBezierPath()
        p.move(to:CGPoint(x:-20,y:-8))
        p.appendArc(withCenter:.zero,radius:20,startAngle:180,endAngle:0,clockwise:true)
        p.line(to:CGPoint(x:20,y:-8))
        draw(p,ink,stroke:w)
        for x in [-22.0,11.0] { draw(box(x,-18,11,21,5),ink) }
    case 5:
        draw(disk(0,0,10.5),ink,stroke:w)
        for k in 0..<8 {
            transformed(0,0,angle:Double(k)*tau/8+phase/8) { line([(0,17),(0,22)],ink,3.6) }
        }
    case 6:
        draw(disk(0,0,22),ink,stroke:3)
        draw(disk(0,0,3.8),ink)
        for k in 0..<4 {
            transformed(0,0,angle:Double(k)*tau/4-phase/2) {
                let p = NSBezierPath()
                p.move(to:.init(x:-1,y:5))
                p.curve(to:.init(x:9,y:14),controlPoint1:.init(x:-5,y:18),controlPoint2:.init(x:1,y:19))
                p.curve(to:.init(x:-1,y:5),controlPoint1:.init(x:17,y:8),controlPoint2:.init(x:6,y:6))
                draw(p,ink)
            }
        }
    case 7:
        for y in -1...1 {
            for x in -1...1 { draw(disk(Double(x*14),Double(y*14),4.9),ink) }
        }
    case 8:
        let moon = NSBezierPath()
        moon.move(to:.init(x:-3,y:20))
        moon.curve(to:.init(x:20,y:-4),controlPoint1:.init(x:-7,y:1),controlPoint2:.init(x:5,y:-9))
        moon.curve(to:.init(x:-20,y:1),controlPoint1:.init(x:12,y:-30),controlPoint2:.init(x:-21,y:-23))
        moon.curve(to:.init(x:-3,y:20),controlPoint1:.init(x:-20,y:11),controlPoint2:.init(x:-12,y:19))
        draw(moon,ink)
        glint(11,11,9+sin(phase)*2,ink)
    default:
        draw(box(-22,-10,44,30,4),ink,stroke:w)
        line([(0,-10),(0,-18)],ink,w)
        line([(-10,-18),(10,-18)],ink,w)
    }
}

private func scene(_ index: Int, _ phase: Double, _ sweep: Double, entering: Bool) {
    let scene = scenes[index]
    let a = scene.preset.appearance
    let pal = scene.palette
    let ink = scene.ink
    let board = NSRect(x:0,y:0,width:width,height:height)
    NSGradient(colors: Array(pal[0...2]))!.draw(in:board,angle:-10)
    let sunX = 1120.0 + Double(index%2)*45
    draw(disk(sunX,192,29),pal[7].withAlphaComponent(0.92))
    for n in 0..<26 {
        let x = 315.0 + Double(n*157 % 985)
        let y = 168.0 + Double(n*71 % 68)
        if abs(x-sunX) < 44 {continue}
        let glow = 0.55+0.4*sin(phase+Double(n))
        if n%5==0 { glint(x,y,6.8,pal[7].withAlphaComponent(glow)) }
        else { draw(disk(x,y,Double(n%3+2)*0.46),pal[7].withAlphaComponent(glow)) }
    }
    for j in 0..<4 {
        let p = NSBezierPath()
        p.move(to: .init(x:0,y:0))
        for n in 0...220 {
            let t = Double(n)/220, k = Double(j)
            let shift = k*2.6+Double(index)*1.35
            let edge = 26*sin(t*10+shift)+12*cos(t*24+shift)+4*sin(t*61+shift)
            let y = 110-27*k + edge + (0.5-t)*(-64) + 40*cos(t*8+shift)*cos(t*6)
            p.line(to: .init(x: t*Double(width), y:max(0,y)*min(1,max(0,(t-0.15)*5))))
        }
        p.line(to: .init(x:width,y:0))
        p.close()
        draw(p,pal[3+j])
    }
    let label = scene.dark ? C.white : color(0x462d22)
    func type(_ text:String,_ y:Double,_ size:Double,_ weight:NSFont.Weight,_ opacity:Double) {
        let font = NSFont.systemFont(ofSize:size,weight:weight)
        (text as NSString).draw(at:NSPoint(x:50,y:y),withAttributes:[.font:font,.foregroundColor:label.withAlphaComponent(opacity)])
    }
    // Retire the complete title before the wipe crosses it. Never splice
    // fragments of two names, even when a browser drops intermediate frames.
    let fade = min(1, max(0, entering ? (sweep-278)/250 : (6-sweep)/194))
    let alpha = fade * fade * (3 - 2 * fade)
    let dy = (entering ? -13.0 : 13.0) * (1 - alpha)
    let language = CommandLine.arguments.dropFirst(2).first
    let headline = language == "zh" ? scene.preset.name : scene.name
    let detail: String
    switch language {
    case "en": detail = ["Gradient", "Solid color", "Diagonal", "Single ink"][index]
    case "zh": detail = ["横向渐变", "纯色背景", "斜向渐变", "同色图标"][index]
    default: detail = scene.preset.name
    }
    type(headline,127+dy,48,.bold,alpha)
    type(detail,83+dy,29,.medium,0.91*alpha)
    for n in scenes.indices {
        draw(box(52+Double(n*38),53,29,6,3),label.withAlphaComponent(n==index ? 0.96:0.26))
    }
    draw(box(299,61,2,118,1), label.withAlphaComponent(0.25))
    let radius = a.cornerRadius * 3
    let body = box(342,64,930,112,radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = C.black.withAlphaComponent(scene.dark ? 0.32:0.16)
    shadow.shadowBlurRadius = 17
    shadow.shadowOffset = .init(width:0,height:-8)
    shadow.set()
    draw(body,pal[1])
    NSGraphicsContext.restoreGraphicsState()
    if a.material == .color {
        let end = a.gradient == .none ? a.tint.rgb : a.endTint.rgb
        NSGradient(starting:a.tint.rgb,ending:end)!.draw(in:body,angle:a.gradient == .diagonal ? -9:0)
    } else {
        NSGradient(starting:color(0x353b46),ending:color(0x171c25))!.draw(in:body,angle:-90)
    }
    draw(body,C.white.withAlphaComponent(index==1 ? 0.6:0.29),stroke:2)
    draw(box(526,94,2,52,1),ink.withAlphaComponent(0.30))
    for i in 0..<10 {
        let x = i<2 ? (398+Double(i)*79) : (581+Double(i-2)*91)
        let pulse = max(0, 1-abs(x-sweep)/146)
        let lift = sin(pulse * .pi/2)
        if lift > 0 {
            draw(box(x-32,88,64,64,18),ink.withAlphaComponent(0.105*lift))
        }
        transformed(x,120+8*lift,scale:1+0.13*lift) {
            glyph(i,ink:ink,phase:phase)
        }
    }
}

@main private enum Tour {
    static func main() throws {
        let dir = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        for n in 0..<(period*scenes.count) {
            try autoreleasepool {
                let ctx = CGContext(data:nil, width:width, height:height, bitsPerComponent:8, bytesPerRow:width*4,
                                    space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx, flipped:false)
                let i = n/period
                let phase = Double(n)*tau/Double(period)
                let t = max(0,Double(n%period-34)/30)
                let sweep = -212 + (Double(width)+424) * (t*t*(3-2*t))
                scene(i,phase,sweep,entering:false)
                if t>0 {
                    NSGraphicsContext.saveGraphicsState()
                    let clip = NSBezierPath()
                    clip.move(to:.zero)
                    clip.line(to:CGPoint(x:sweep-47,y:0))
                    clip.curve(to:CGPoint(x:sweep+47,y:Double(height)),controlPoint1:CGPoint(x:sweep-38,y:88),
                               controlPoint2:CGPoint(x:sweep+38,y:152))
                    clip.line(to:CGPoint(x:0,y:height))
                    clip.close()
                    clip.addClip()
                    scene((i+1)%scenes.count,phase,sweep,entering:true)
                    NSGraphicsContext.restoreGraphicsState()
                }
                NSGraphicsContext.restoreGraphicsState()
                let b = NSBitmapImageRep(cgImage:ctx.makeImage()!)
                try b.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(String(format:"%03d.png",n)))
            }
        }
    }
}
