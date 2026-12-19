import AppKit
import ScreenCaptureKit

enum ScreenMode: String, CaseIterable {
    case window = "窗口翻译", display = "全屏翻译", region = "选区翻译"
    var symbol: String {
        switch self { case .window: "macwindow"; case .display: "display"; case .region: "viewfinder" }
    }
    var shortcut: String {
        switch self { case .window: "W"; case .display: "S"; case .region: "R" }
    }
}

struct CaptureError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

struct WindowInfo {
    let id: CGWindowID
    let title: String
    let pid: pid_t
    let frame: CGRect
}

enum Target {
    case window(CGWindowID)
    case display(CGDirectDisplayID)
    case region(CGDirectDisplayID, CGRect)
}

struct CaptureFrame {
    let image: CGImage
    let frame: CGRect
    let target: Target

    @MainActor func screenContext(content:SCShareableContent,mode:VocabularyMode) async -> ScreenContext {
        if mode == .general || mode == .music { return .entire(mode) }
        if mode == .blender { return await Self.blenderContext() }
        var domains = [pid_t:VocabularyMode]()
        for app in content.applications {
            let domain = VocabularyMode.application(name:app.applicationName,identifier:app.bundleIdentifier)
            if domain != .general { domains[app.processID] = domain }
        }
        guard !domains.isEmpty else { return .empty }
        var surfaces = [ScreenContext.Surface]()
        var blenderPID:pid_t?
        switch target {
        case .window(let id):
            guard let pid = content.windows.first(where:{ $0.windowID == id })?.owningApplication?.processID,
                  let domain = domains[pid] else { return .empty }
            if domain == .blender { blenderPID = pid }
            surfaces = [.init(bounds:CGRect(x:0,y:0,width:1,height:1),domain:domain)]
        case .region,.display:
            for window in Capture.windows() where window.frame.intersects(frame) {
                #if DEBUG
                // The diagnostic content filter includes only its isolated test window.
                if let fixture = Capture.fixture, window.id != fixture.windowID { continue }
                #endif
                let local = Coordinates.local(window.frame.intersection(frame),in:frame)
                let box = CGRect(x:local.minX/frame.width,y:local.minY/frame.height,
                                 width:local.width/frame.width,height:local.height/frame.height)
                let domain = domains[window.pid] ?? .general
                surfaces.append(.init(bounds:box,domain:domain))
                if domain == .blender { blenderPID = window.pid }
                if box.contains(CGRect(x:0,y:0,width:1,height:1)) { break }
            }
            if !surfaces.contains(where:{ $0.domain != .general }) { return .empty }
        }
        guard let blenderPID,let url = NSRunningApplication(processIdentifier:blenderPID)?.bundleURL else {
            return ScreenContext(surfaces:surfaces,terms:[:])
        }
        let terms = await BlenderCatalog.shared.terms(at:url)
        return ScreenContext(surfaces:surfaces,terms:terms)
    }

    @MainActor static func blenderContext() async -> ScreenContext {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"org.blenderfoundation.blender")
            else { return .entire(.blender) }
        return .entire(.blender,terms:await BlenderCatalog.shared.terms(at:url))
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    static var underMouse: NSScreen? {
        screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? main
    }
}

enum Coordinates {
    static func flip(_ rect:CGRect, height:CGFloat) -> CGRect {
        CGRect(x:rect.minX, y:height-rect.maxY, width:rect.width, height:rect.height)
    }
    static func local(_ rect:CGRect, in frame:CGRect) -> CGRect {
        let relative = rect.offsetBy(dx:-frame.minX, dy:-frame.minY)
        return flip(relative, height:frame.height)
    }
}

@MainActor
enum Capture {
    #if DEBUG
    static var fixture: SCWindow?
    #endif
    static var permitted: Bool { CGPreflightScreenCaptureAccess() }

    static func content() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:true)
    }

    // Front to back order lets the picker hit-test windows and the overlay mask occluded areas.
    static func windows() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]],
              let height = NSScreen.screens.first?.frame.height else { return [] }
        return list.compactMap { info in
            let owner = info[kCGWindowOwnerName as String] as? String ?? "窗口"
            guard let level = info[kCGWindowLayer as String] as? Int,
                  level == 0 || (level > 0 && level < NSWindow.Level.statusBar.rawValue &&
                                 VocabularyMode.application(name:owner,identifier:"") == .music),
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation:dict),
                  bounds.width > 8, bounds.height > 8,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            return WindowInfo(id:id, title:owner, pid:pid,
                              frame:Coordinates.flip(bounds, height:height))
        }
    }

    static func snapshot(_ target:Target, content:SCShareableContent) async throws -> CaptureFrame {
        let config = SCStreamConfiguration()
        config.showsCursor = false
        config.captureResolution = .best
        var filter: SCContentFilter
        let frame: CGRect
        switch target {
        case .window(let id):
            guard let window = content.windows.first(where: { $0.windowID == id && $0.isOnScreen }),
                  let height = NSScreen.screens.first?.frame.height else {
                throw CaptureError("目标窗口已关闭或移到其他桌面，请重新选择。")
            }
            filter = SCContentFilter(desktopIndependentWindow: window)
            config.ignoreShadowsSingleWindow = true
            config.shouldBeOpaque = true
            frame = Coordinates.flip(window.frame, height:height)
        case .display(let id), .region(let id, _):
            guard let display = content.displays.first(where: { $0.displayID == id }),
                  let screen = NSScreen.screens.first(where: { $0.displayID == id }) else {
                throw CaptureError("显示器已断开，请重新选择。")
            }
            let mine = content.applications.filter { $0.processID == getpid() }
            if !mine.isEmpty {
                filter = SCContentFilter(display:display, excludingApplications:mine, exceptingWindows:[])
            } else {
                filter = SCContentFilter(display:display,excludingWindows:content.windows.filter { $0.owningApplication?.processID == getpid() })
            }
            #if DEBUG
            // Exercise display/region sampling without capturing the user's desktop.
            if let fixture {
                guard #available(macOS 14.2, *) else { throw CaptureError("Isolated display tests require macOS 14.2") }
                filter = SCContentFilter(display:display,including:[fixture])
                filter.includeMenuBar = false
            }
            #endif
            if case .region(_, let area) = target {
                frame = area.intersection(screen.frame)
                guard !frame.isNull else { throw CaptureError("显示器布局已改变，请重新框选。") }
                config.sourceRect = Coordinates.local(frame,in:screen.frame)
            } else {
                frame = screen.frame
                config.sourceRect = CGRect(origin:.zero,size:frame.size)
            }
        }
        let scale = min(2, max(1,CGFloat(filter.pointPixelScale)))
        config.width = max(2,Int((frame.width*scale).rounded()))
        config.height = max(2,Int((frame.height*scale).rounded()))
        let image = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
        return CaptureFrame(image:image,frame:frame,target:target)
    }
}

final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class TargetPicker {
    private var panels = [NSPanel]()
    private var eventMonitor: Any?
    private var completion: ((Target?) -> Void)?
    private var windows = [WindowInfo]()

    func show(mode:ScreenMode, completion:@escaping (Target?) -> Void) {
        close()
        self.completion = completion
        if mode == .window { windows = Capture.windows() }
        for screen in NSScreen.screens {
            let panel = SelectionPanel(contentRect:screen.frame,styleMask:[.borderless],backing:.buffered,defer:false)
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
            panel.acceptsMouseMovedEvents = true
            let view = PickerCanvas(frame:CGRect(origin:.zero,size:screen.frame.size))
            view.isRegion = mode == .region
            view.displayID = screen.displayID
            view.picker = self
            panel.contentView = view
            panel.setFrame(screen.frame,display:false)
            panels.append(panel)
            panel.orderFrontRegardless()
            if screen.frame.contains(NSEvent.mouseLocation) { panel.makeKey() }
        }
        hover(at:NSEvent.mouseLocation)
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.finish(nil); return nil }
            return event
        }
    }
    func hover(at point:CGPoint) {
        let hit = windows.first { $0.frame.contains(point) }
        for panel in panels {
            guard let view = panel.contentView as? PickerCanvas, !view.isRegion else { continue }
            view.hit = hit
            view.needsDisplay = true
        }
    }
    func finish(_ target:Target?) {
        let done = completion
        close()
        done?(target)
    }
    func close() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        windows.removeAll()
        completion = nil
    }
}

final class PickerCanvas: NSView {
    var isRegion = false
    var displayID: CGDirectDisplayID = 0
    weak var picker: TargetPicker?
    var hit: WindowInfo?
    private var start: CGPoint?
    private var area: CGRect?
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:isRegion ? .crosshair : .pointingHand) }
    override func mouseMoved(with event:NSEvent) { picker?.hover(at:NSEvent.mouseLocation) }
    override func rightMouseDown(with event:NSEvent) { picker?.finish(nil) }
    override func cancelOperation(_ sender: Any?) { picker?.finish(nil) }
    override func mouseDown(with event:NSEvent) {
        if isRegion { start = event.locationInWindow; area = nil }
        else { picker?.hover(at:NSEvent.mouseLocation) }
    }
    override func mouseDragged(with event:NSEvent) {
        guard let start else { return }
        let p = event.locationInWindow
        area = CGRect(x:min(p.x,start.x), y:min(p.y,start.y), width:abs(p.x-start.x), height:abs(p.y-start.y)).integral.intersection(bounds)
        needsDisplay = true
    }
    override func mouseUp(with event:NSEvent) {
        if isRegion {
            mouseDragged(with:event)
            guard let area, let window, area.width >= 8, area.height >= 8 else { return }
            picker?.finish(.region(displayID,window.convertToScreen(area)))
        } else if let hit { picker?.finish(.window(hit.id)) }
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()
        var title = isRegion ? "拖动框选翻译区域" : "点选要翻译的窗口"
        if let rect = isRegion ? area : hit.flatMap({ window?.convertFromScreen($0.frame) }) {
            NSColor.clear.setFill()
            rect.fill(using:.copy)
            NSColor.systemBlue.setStroke()
            let path = NSBezierPath(rect:rect.insetBy(dx:1.5,dy:1.5))
            path.lineWidth = 3
            path.stroke()
            if isRegion { title = "\(Int(rect.width)) × \(Int(rect.height))" }
            else if let hit { title = "点击翻译  ·  " + hit.title }
        }
        let caption = (title+"      Esc 取消") as NSString
        let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:15,weight:.medium),.foregroundColor:NSColor.white]
        let size = caption.size(withAttributes:attrs)
        let box = CGRect(x:bounds.midX-size.width/2-18,y:bounds.maxY-108,width:size.width+36,height:size.height+20)
        NSColor(white:0.08,alpha:0.92).setFill()
        NSBezierPath(roundedRect:box,xRadius:13,yRadius:13).fill()
        caption.draw(at:CGPoint(x:box.minX+18,y:box.minY+10),withAttributes:attrs)
    }
}
