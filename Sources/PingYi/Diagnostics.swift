#if DEBUG
import SwiftUI
import ScreenCaptureKit

@MainActor
enum Diagnostics {
    static func run(window:NSWindow,state:AppState) async {
        do {
            let destination = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(".build/screens")
            try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
            if let pos = CommandLine.arguments.firstIndex(of:"--blender"), let pid = pid_t(CommandLine.arguments[pos+1]) {
                try await checkBlender(pid:pid,state:state,destination:destination)
                NSApp.terminate(nil)
                return
            }
            func save(_ name:String) async throws {
                try await Task.sleep(for:.milliseconds(400))
                let v = window.contentView!
                let rep = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
                v.cacheDisplay(in:v.bounds,to:rep)
                try rep.representation(using:.png,properties:[:])!.write(to:destination.appendingPathComponent(name+".png"))
            }
            try await save("home")
            print("Permission:",state.permitted,"Unavailable shortcuts:",state.shortcutFailures,"Terms:",Lexicon.builtin.count)
            let image = Sample.image()!
            try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!
                .write(to:destination.appendingPathComponent("original.png"))
            print("Start OCR",Date()); fflush(stdout)
            state.process(image:image,title:"示例界面",source:"en")
            for _ in 0...900 where state.busy { try await Task.sleep(for:.milliseconds(100)) }
            print("End OCR",Date(),state.notice ?? ""); try await save("result")
            if let item = state.detail {
                print("OCR:",item.report.lines.count,"translated:",item.report.count)
                print(item.report.bilingual)
                let rendered = try LabelCanvas.renderPNG(image,lines:item.report.lines,style:state.style)
                try rendered.write(to:destination.appendingPathComponent("translated.png"))
                guard NSBitmapImageRep(data:rendered)?.pixelsWide == image.width else { throw CaptureError("PNG width changed") }
                guard item.report.count >= 5 else { throw CaptureError("OCR test failed") }
            } else { throw CaptureError("No result") }
            state.detail = nil
            for page in [Page.settings,.glossary,.help,.history] {
                state.page = page
                try await save(String(describing:page))
            }
            print("UI checks finished")
            if let i = CommandLine.arguments.firstIndex(of:"--fixture"), let pid = pid_t(CommandLine.arguments[i+1]) {
                try await verifyScreenModes(pid:pid,state:state)
            }
        } catch {
            print("UI check failed:",error)
            exit(1)
        }
        NSApp.terminate(nil)
    }

    static func checkBlender(pid:pid_t,state:AppState,destination:URL) async throws {
        guard Capture.permitted else { throw CaptureError("Screen recording not available") }
        let content = try await Capture.content()
        guard let fixture = content.windows.first(where:{ $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 800 }),
              let info = Capture.windows().first(where:{ $0.id == fixture.windowID }),
              let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x:info.frame.midX,y:info.frame.midY)) })
        else { throw CaptureError("Blender test window missing") }
        Capture.fixture = fixture
        state.monitor = String(screen.displayID)
        state.live = false
        let start = Date()
        print("Blender fixture",fixture.owningApplication?.bundleIdentifier ?? "?",pid,"listed",content.applications.contains(where:{$0.processID==pid}))
        state.start(.display)
        print("Started",state.active,state.busy)
        fflush(stdout)
        NSRunningApplication(processIdentifier:pid)?.activate()
        var interim = false
        for _ in 0..<1800 {
            try await Task.sleep(for:.milliseconds(100))
            if let report = state.latest, state.busy, !interim {
                print("Blender preview",report.count,"seconds",Date().timeIntervalSince(start)); fflush(stdout)
                interim = true
            }
            if !state.busy || !state.active { break }
        }
        guard let report = state.latest,!state.busy,state.blenderActive else {
            print("Stopped",state.active,state.busy,state.blenderActive,state.latest?.count as Any)
            throw CaptureError("Blender was not recognized. "+(state.notice ?? ""))
        }
        print("Blender result", report.count, "seconds", Date().timeIntervalSince(start))
        let output = report.output
        let required = ["渲染","几何节点","物体模式","立方体","摄像机","运动路径","视图显示","自定义属性"]
        let missed = required.filter { !output.contains($0) }
        print("Missing", missed)
        print(report.lines.filter(\.didTranslate).map { $0.text+"→"+$0.output }.joined(separator:" | "))
        guard let layer = NSApp.windows.first(where: { $0.contentView is LabelCanvas && $0.isVisible && $0.ignoresMouseEvents }) else {
            throw CaptureError("No Blender overlay")
        }
        try await Task.sleep(for:.milliseconds(350))
        let updated = try await Capture.content()
        guard let display = updated.displays.first(where:{ $0.displayID == screen.displayID }),
              let overlay = updated.windows.first(where:{ $0.windowID == CGWindowID(layer.windowNumber) }) else {
            throw CaptureError("Overlay is not on screen")
        }
        // Capture the same test scene twice. Only the second pass includes the label layer.
        for (name, windows) in [("blender-original",[fixture]), ("blender",[fixture,overlay])] {
            let filter = SCContentFilter(display:display,including:windows)
            filter.includeMenuBar = false
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(origin:.zero,size:screen.frame.size)
            config.width = Int(screen.frame.width*2); config.height = Int(screen.frame.height*2)
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
            guard let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
                throw CaptureError("Unable to encode Blender screenshot")
            }
            try data.write(to:destination.appendingPathComponent(name+".png"))
        }
        guard let bar = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.frame.width == 420 }),
              bar.frame.maxY < screen.visibleFrame.maxY-120 else { throw CaptureError("Blender menus obscured") }
        guard !report.lines.contains(where: { $0.didTranslate && ["lor","Jih"].contains($0.text) }) else { throw CaptureError("Icon treated as text") }
        state.stop(restore:false)
        guard missed.isEmpty && report.count > 40 else { throw CaptureError("Blender translation coverage failed") }
    }

    static func verifyScreenModes(pid:pid_t,state:AppState) async throws {
        guard Capture.permitted else { throw CaptureError("Permission not available") }
        let content = try await Capture.content()
        guard let fixture = content.windows.first(where:{ $0.owningApplication?.processID == pid && $0.windowLayer == 0 }),
              let info = Capture.windows().first(where:{ $0.id == fixture.windowID }),
              let screen = NSScreen.screens.first(where: { $0.frame.contains(info.frame) }) else {
            throw CaptureError("Missing fixture")
        }
        print("Displays",NSScreen.screens.map { ($0.displayID,$0.frame) })
        Capture.fixture = fixture
        let savedMonitor = state.monitor, savedLive = state.live
        defer { state.monitor = savedMonitor; state.live = savedLive }
        state.monitor = String(screen.displayID)
        state.live = false
        for mode in [ScreenMode.region,.display,.window] {
            print("Testing",mode.rawValue); fflush(stdout)
            state.start(mode)
            if mode == .window { state.picker.finish(.window(info.id)) }
            if mode == .region { state.picker.finish(.region(screen.displayID,info.frame.insetBy(dx:10,dy:10))) }
            for _ in 0...800 {
                try await Task.sleep(for:.milliseconds(100))
                if state.latest != nil || !state.active { break }
            }
            guard let result = state.latest else { throw CaptureError("Capture failed. "+(state.notice ?? "")) }
            print("Translated",result.count,"items. App active:",state.active)
            guard result.count >= 5 else { throw CaptureError("Missing translations in "+mode.rawValue) }
            let labels = NSApp.windows.filter { $0.contentView is LabelCanvas && $0.isVisible && $0.ignoresMouseEvents }
            guard let layer = labels.first else { throw CaptureError("Missing overlay") }
            guard let found = result.lines.first(where:{ $0.output == "通用设置" })?.box else { throw CaptureError("Title missing") }
            let x = layer.frame.minX + found.minX*layer.frame.width
            let y = layer.frame.maxY - found.maxY*layer.frame.height
            print("Rendered title origin", x-info.frame.minX, y-info.frame.minY, "bounds",layer.frame,"fixture",info.frame,"normalized",found)
            guard abs(x-info.frame.minX-45)<10 && abs(y-info.frame.minY-(info.frame.height-72))<14 else {
                throw CaptureError("Overlay position mismatch")
            }
            state.toggle()
            guard !layer.isVisible else { throw CaptureError("Hide failed") }
            state.toggle()
            guard layer.isVisible else { throw CaptureError("Reveal failed") }
            if mode == .window {
                guard let strip = NSApp.windows.first(where:{ $0 is NSPanel && $0.isVisible && $0.frame.width == 420 }),
                      let view = strip.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw CaptureError("Missing control strip") }
                view.cacheDisplay(in:view.bounds,to:rep)
                try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/screens/strip.png"))
                let firstDate = state.history.first?.date
                let firstCount = state.history.count
                state.switchLive()
                try await Task.sleep(for:.seconds(1.5))
                state.switchLive()
                guard state.latest?.count == result.count, state.history.count == firstCount,
                      !state.keepHistory || state.history.first?.date != firstDate else { throw CaptureError("Live mode failed") }
                print("Live refresh and session grouping passed")
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name("PingYiFixture.resize"),object:String(pid),userInfo:nil,deliverImmediately:true)
                let expected = info.frame.insetBy(dx:-45,dy:-25)
                for _ in 0..<100 {
                    try await Task.sleep(for:.milliseconds(100))
                    if layer.isVisible && layer.frame == expected && !state.busy { break }
                }
                guard !state.live, layer.isVisible, layer.frame == expected, state.latest?.count == result.count,
                      state.history.count == firstCount else { throw CaptureError("Window resize recovery failed") }
                print("Window resize passed",layer.frame.size)
            }
            state.stop(restore:false)
        }
        print("Screen checks finished")
    }
}
#endif
