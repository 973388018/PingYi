import AppKit

let folder = URL(fileURLWithPath: ".build/AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func rgb(_ n:Int) -> NSColor {
    .init(srgbRed: CGFloat(n >> 16)/255, green: CGFloat((n>>8)&255)/255, blue: CGFloat(n&255)/255, alpha: 1)
}
func draw(_ w: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: w, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let c = NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current = c
    c.cgContext.scaleBy(x: CGFloat(w)/1024, y: CGFloat(w)/1024)
    func tile(_ rect: NSRect, _ radius: CGFloat, _ top:Int, _ bottom:Int) {
        let p = NSBezierPath(roundedRect:rect, xRadius:radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = rgb(0x0a1c58).withAlphaComponent(0.28)
        shadow.shadowBlurRadius = CGFloat(w) * 0.023
        shadow.shadowOffset = .init(width:0,height: -CGFloat(w) * 0.013)
        shadow.set()
        rgb(bottom).setFill()
        p.fill()
        NSGraphicsContext.restoreGraphicsState()
        // Use deterministic colour stops so the Retina icon also compresses
        // well at 1024 px, without per-pixel dithering in the large flat areas.
        NSGraphicsContext.saveGraphicsState()
        p.addClip()
        c.cgContext.setShouldAntialias(false)
        let start = rgb(top), end = rgb(bottom)
        let step = CGFloat(1024) / CGFloat(w)
        for row in 0..<w {
            let y = step * CGFloat(row)
            if y+step < rect.minY || y > rect.maxY { continue }
            let t = max(0,min(1,(y-rect.minY)/rect.height))
            end.blended(withFraction:t,of:start)!.setFill()
            NSRect(x:0,y:y,width:1024,height:step).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.32).setStroke()
        p.lineWidth = 4
        p.stroke()
    }
    func label(_ str: String, _ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Int) {
        let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize: size,weight:.bold),.foregroundColor:rgb(color)]
        let s = str.size(withAttributes:attrs)
        str.draw(at:.init(x:x-s.width/2,y:y-s.height/2),withAttributes:attrs)
    }
    tile(.init(x:100,y:100,width:824,height:824),188,0x6594ff,0x3045d8)
    tile(.init(x:202,y:391,width:434,height:422),99,0x8ef5fb,0x54bfff)
    label("A",405,603,306,0x163a9c)
    tile(.init(x:393,y:202,width:427,height:425),99,0xffffff,0xe5f1ff)
    label("文",607,430,297,0x2e50cf)
    return rep.representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let suffix = scale==2 ? "@2x" : ""
        try draw(size*scale).write(to:folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
