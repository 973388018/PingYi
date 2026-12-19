import SwiftUI

struct LabelStyle: Equatable {
    var theme: String = "auto"
    var size: Double = 1
    var opacity: Double = 1
}

// A small sampling grid keeps the text labels close to the original interface colours.
struct Palette {
    private let w: Int
    private let h: Int
    private var bytes: [UInt8]
    init(image:CGImage, sample:Bool = true) {
        let ratio = min(1, 1500.0 / Double(max(image.width,image.height)))
        w = max(1,Int(Double(image.width)*ratio))
        h = max(1,Int(Double(image.height)*ratio))
        guard sample else { bytes = []; return }
        bytes = [UInt8](repeating:255,count:w*h*4)
        let width = w, height = h
        bytes.withUnsafeMutableBytes { data in
            guard let context = CGContext(data:data.baseAddress,width:width,height:height,bitsPerComponent:8,
                                          bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.interpolationQuality = .low
            context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
        }
    }
    func colors(for rect:CGRect, theme:String) -> (NSColor,NSColor) {
        if theme == "dark" { return (NSColor(white:0.10,alpha:1),.white) }
        if theme == "light" { return (.white,.black) }
        var samples = [(luma:Double,r:Double,g:Double,b:Double)]()
        samples.reserveCapacity(18)
        for step in 0...8 {
            for row in [rect.minY,rect.maxY] {
                let x = max(0,min(w-1,Int((rect.minX+rect.width*CGFloat(step)/8)*CGFloat(w))))
                let y = max(0,min(h-1,Int(row*CGFloat(h))))
                let i = (y*w+x)*4
                let r = Double(bytes[i])/255, g = Double(bytes[i+1])/255, b = Double(bytes[i+2])/255
                samples.append((0.299*r+0.587*g+0.114*b,r,g,b))
            }
        }
        let median = samples.sorted { $0.0 < $1.0 }[samples.count/2]
        return (NSColor(srgbRed:median.r,green:median.g,blue:median.b,alpha:1),median.luma > 0.56 ? NSColor(white:0.09,alpha:1) : .white)
    }
}

enum LabelLayout {
    // The previous implementation rescanned all lines for each painted label.
    // In a sorted column the nearest neighbour must be adjacent.
    static func alignmentGaps(_ lines:[Fragment]) -> [CGFloat] {
        let order = lines.indices.sorted { lines[$0].box.minX < lines[$1].box.minX }
        var gaps = Array(repeating:CGFloat.infinity,count:lines.count)
        for (a,b) in zip(order,order.dropFirst()) {
            let distance = lines[b].box.minX - lines[a].box.minX
            gaps[a] = min(gaps[a],distance)
            gaps[b] = min(gaps[b],distance)
        }
        return gaps
    }
}

struct ResizeTracker {
    private var pending: CGSize?
    private var since: TimeInterval = 0
    private var requested = false
    enum Action { case show, hide, refresh }

    mutating func update(content:CGSize,window:CGSize,now:TimeInterval) -> Action {
        guard abs(content.width-window.width)>2 || abs(content.height-window.height)>2 else {
            self = ResizeTracker()
            return .show
        }
        if pending != window {
            pending = window
            since = now
            requested = false
        }
        if !requested && now-since >= 0.3 {
            requested = true
            return .refresh
        }
        return .hide
    }
}

final class LabelCanvas: NSView {
    var backgroundImage: CGImage?
    private var lines: [Fragment] = []
    private var colors: [(NSColor,NSColor)] = []
    private var gaps = [CGFloat]()
    private var style = LabelStyle()
    var masks = [CGRect]() { didSet { if oldValue != masks { needsDisplay = true } } }
    func set(_ lines:[Fragment], image:CGImage, style:LabelStyle) {
        let next = lines.filter(\.didTranslate)
        let layoutChanged = self.lines != next || self.style != style
        let palette = Palette(image:image,sample:style.theme == "auto" && !next.isEmpty)
        let nextColors = next.map { palette.colors(for:$0.box,theme:style.theme) }
        if !layoutChanged, backgroundImage == nil,
           colors.elementsEqual(nextColors,by:{ $0.0 == $1.0 && $0.1 == $1.1 }) { return }
        self.lines = next
        self.style = style
        if layoutChanged { gaps = LabelLayout.alignmentGaps(next) }
        colors = nextColors
        needsDisplay = true
    }
    static func renderPNG(_ image:CGImage,lines:[Fragment],style:LabelStyle) throws -> Data {
        let width = image.width, height = image.height
        let scale: CGFloat = width >= 900 ? 2 : 1
        let rect = NSRect(x:0,y:0,width:CGFloat(width)/scale,height:CGFloat(height)/scale)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
              let context = NSGraphicsContext(bitmapImageRep:bitmap) else { throw CaptureError("无法创建图片") }
        let canvas = LabelCanvas(frame:rect)
        canvas.backgroundImage = image
        canvas.set(lines,image:image,style:style)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x:scale,y:scale)
        canvas.draw(rect)
        guard let data = bitmap.representation(using:.png,properties:[:]) else { throw CaptureError("无法生成 PNG") }
        return data
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using:.copy)
        if let backgroundImage { NSGraphicsContext.current?.cgContext.draw(backgroundImage,in:bounds) }
        for (index,line) in lines.enumerated() {
            let b = line.box
            let box = CGRect(x:bounds.width*b.minX,y:bounds.height*(1-b.maxY),
                             width:bounds.width*b.width,height:bounds.height*b.height)
            guard box.width >= 4, box.height >= 3 else { continue }
            let text = line.output as NSString
            var size = min(35,max(10,box.height*0.97))*style.size
            let width = text.size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.medium)]).width
            if width > box.width + 3 {
                size = max(min(size,9),size*(box.width+3)/width)
            }
            let (bg,fg) = colors[index]
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            paragraph.alignment = gaps[index]*bounds.width < 3 ? .left : .center
            let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.medium),.foregroundColor:fg,.paragraphStyle:paragraph]
            let measurement = text.size(withAttributes:attrs)
            let area = CGRect(x:box.minX-2,y:box.midY-max(box.height+2,measurement.height)/2,
                              width:box.width+4,height:max(box.height+2,measurement.height))
            guard !masks.contains(where: { $0.intersects(area) }) else { continue }
            bg.withAlphaComponent(style.opacity).setFill()
            NSBezierPath(roundedRect:area,xRadius:3,yRadius:3).fill()
            text.draw(in:CGRect(x:area.minX,y:box.midY-measurement.height/2,width:area.width,height:measurement.height+1),withAttributes:attrs)
        }
    }
}

@MainActor
final class Overlay {
    private struct Layer {
        let panel: NSPanel
        let canvas: LabelCanvas
        let target: Target
        var size: CGSize
    }
    private var layers: [Layer] = []
    private var bar: NSPanel?
    private var initialBarOrigin:CGPoint?
    private var watch: Timer?
    private var visible = true
    private var windowMissing: (() -> Void)?
    private var windowResized: (() -> Void)?
    private var resize = ResizeTracker()

    private func panel(_ rect:CGRect) -> NSPanel {
        let p = NSPanel(contentRect:rect,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        p.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+2)
        p.setFrame(rect,display:false)
        return p
    }

    func showControls(state:AppState, screen:NSScreen) {
        guard bar == nil else { return }
        let bounds = screen.visibleFrame
        let p = panel(CGRect(x:bounds.midX-210,y:bounds.maxY-73,width:420,height:64))
        p.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+3)
        p.isMovableByWindowBackground = true
        p.contentView = NSHostingView(rootView:ControlStrip(state:state))
        p.orderFrontRegardless()
        bar = p
        initialBarOrigin = p.frame.origin
        windowMissing = { [weak state] in state?.stop(restore:false) }
        windowResized = { [weak state] in
            guard let state, state.active else { return }
            state.refresh()
        }
    }
    func avoidBlenderMenus(in frame:CGRect) {
        guard let bar, bar.frame.origin == initialBarOrigin, let screen = bar.screen,
              frame.contains(CGPoint(x:bar.frame.midX,y:bar.frame.midY)) else { return }
        let area = screen.visibleFrame.intersection(frame)
        guard area.height >= 460 else { return }
        bar.setFrameOrigin(CGPoint(x:bar.frame.minX,y:area.minY+max(110,area.height*0.13)))
        initialBarOrigin = nil
    }
    func render(_ batch:[(Int,CaptureFrame,Report)], style:LabelStyle) {
        for (index,frame,report) in batch {
            if layers.count <= index {
                let p = panel(frame.frame)
                p.ignoresMouseEvents = true
                let canvas = LabelCanvas(frame:CGRect(origin:.zero,size:frame.frame.size))
                p.contentView = canvas
                layers.append(Layer(panel:p,canvas:canvas,target:frame.target,size:frame.frame.size))
            }
            let layer = layers[index]
            layers[index].size = frame.frame.size
            if case .window = frame.target { resize = ResizeTracker() }
            if layer.panel.frame != frame.frame { layer.panel.setFrame(frame.frame,display:false) }
            layer.canvas.set(report.lines,image:frame.image,style:style)
            if case .window = frame.target, watch == nil {
                watch = Timer.scheduledTimer(withTimeInterval:0.18,repeats:true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.sync() }
                }
            }
        }
        sync()
    }
    func reveal(_ value:Bool) { visible = value; sync() }
    private func sync() {
        for layer in layers {
            if case .window(let id) = layer.target {
                let windows = Capture.windows()
                guard let idx = windows.firstIndex(where: { $0.id == id }) else {
                    windowMissing?()
                    return
                }
                let frame = windows[idx].frame
                let action = resize.update(content:layer.size,window:frame.size,now:ProcessInfo.processInfo.systemUptime)
                if action != .show {
                    if layer.panel.isVisible { layer.panel.orderOut(nil) }
                    if action == .refresh { windowResized?() }
                    continue
                }
                if frame != layer.panel.frame { layer.panel.setFrame(frame,display:false) }
                layer.canvas.masks = windows.prefix(idx).filter { $0.frame.intersects(frame) }
                    .map { $0.frame.offsetBy(dx:-frame.minX,dy:-frame.minY) }
            }
            if visible && !layer.panel.isVisible { layer.panel.orderFrontRegardless() }
            if !visible && layer.panel.isVisible { layer.panel.orderOut(nil) }
        }
    }
    func close() {
        watch?.invalidate()
        watch = nil
        windowMissing = nil
        windowResized = nil
        resize = ResizeTracker()
        bar?.orderOut(nil)
        bar = nil
        initialBarOrigin = nil
        layers.forEach { $0.panel.orderOut(nil) }
        layers.removeAll()
        visible = true
    }
}

private struct Grip: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event:NSEvent) { window?.performDrag(with:event) }
    }
    func makeNSView(context:Context) -> DragView { DragView() }
    func updateNSView(_ nsView:DragView,context:Context) {}
}

struct ControlStrip: View {
    @ObservedObject var state: AppState
    var body: some View {
        HStack(spacing:11) {
            Image(systemName:"circle.grid.2x2.fill").foregroundStyle(.white.opacity(0.55))
                .frame(width:23,height:32).overlay(Grip()).help("拖动工具条")
            if state.busy { ProgressView().controlSize(.small).colorScheme(.dark) }
            else { Circle().fill(state.latest?.warning == nil ? Color.mint : Color.orange).frame(width:7,height:7) }
            Button(state.stripTitle) { state.showLatest() }.disabled(state.latest == nil)
                .font(.system(size:13,weight:.medium)).lineLimit(1)
                .help(state.latest?.warning ?? "查看对照文本")
            Spacer(minLength:0)
            tool(state.showing ? "eye" : "eye.slash","切换原文和译文  ⌥⌘T") { state.toggle() }
            tool("arrow.clockwise","刷新变化区域，按住 ⌥ 点击可完整重识别") { state.refresh(force:NSEvent.modifierFlags.contains(.option)) }
            tool(state.live ? "pause.circle" : "play.circle",state.live ? "暂停实时翻译" : "开启实时翻译") { state.switchLive() }
            tool("doc.on.doc","复制译文") { state.copyLatest() }.disabled(state.latest == nil)
            tool("list.bullet.rectangle","查看对照文本") { state.showLatest() }.disabled(state.latest == nil)
            Divider().frame(height:17).overlay(.white.opacity(0.2))
            tool("xmark","结束翻译  ⌥⌘X") { state.stop(restore:false) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal,13)
        .frame(width:400,height:44)
        .background(Color(red:0.085,green:0.105,blue:0.17).opacity(0.96),in:Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.21)))
        .shadow(color:.black.opacity(0.22),radius:6,y:3)
        .frame(width:420,height:64)
        .background {
            if #available(macOS 15.0, *), Translator.useRelay {
                TranslationHost(relay:state.translator.relay)
            }
        }
    }
    func tool(_ icon:String,_ hint:String,action:@escaping ()->Void) -> some View {
        Button(action:action) { Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:21,height:32).contentShape(Rectangle()) }.help(hint)
    }
}
