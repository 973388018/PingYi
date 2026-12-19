import SwiftUI
import Translation
import UniformTypeIdentifiers

enum Page: String, CaseIterable {
    case home = "屏幕翻译", history = "翻译记录", glossary = "术语库", settings = "偏好设置", help = "使用指南"
    var icon: String {
        switch self {
        case .home: "viewfinder"
        case .history: "clock.arrow.circlepath"
        case .glossary: "book.closed"
        case .settings: "gearshape"
        case .help: "questionmark.circle"
        }
    }
}

struct Record: Identifiable {
    let id: UUID
    let date: Date
    let title: String
    let icon: String
    let report: Report
}

@MainActor
final class AppState: ObservableObject {
    weak var window: NSWindow?
    let translator = Translator()
    let picker = TargetPicker()
    let overlay = Overlay()
    #if DEBUG
    let prefs = CommandLine.arguments.contains("--check-ui") ? UserDefaults(suiteName:"com.haojun.pingyi.uitests")! : UserDefaults.standard
    #else
    let prefs = UserDefaults.standard
    #endif

    @Published var page = Page.home
    @Published var history = [Record]()
    @Published var detail: Record?
    @Published var preview: CGImage?
    @Published var latest: Report?
    @Published var blenderActive = false
    @Published var active = false
    @Published var busy = false
    @Published var showing = true
    @Published var notice: String?
    @Published var stripMessage: String?
    @Published var permitted = false
    @Published var pack: LanguageAvailability.Status?
    @Published var packID = "en"
    @Published var configuration: TranslationSession.Configuration?
    @Published var downloading = false
    var toggleHotkeys: ((Bool) -> Void)?
    @Published var hotkeysEnabled = true { didSet {
        prefs.set(hotkeysEnabled,forKey:"hotkeysEnabled")
        toggleHotkeys?(hotkeysEnabled)
    }}
    @Published var shortcutFailures = [String]()
    @Published var screens = NSScreen.screens
    @Published var monitor = "pointer" { didSet { prefs.set(monitor,forKey:"monitor") } }
    @Published var language = "auto" {
        didSet {
            prefs.set(language,forKey:"language")
            checkPack(language == "auto" ? "en" : language)
        }
    }
    @Published var live = false { didSet { prefs.set(live,forKey:"live") } }
    @Published var delay = 2.0 { didSet { prefs.set(delay,forKey:"delay") } }
    @Published var theme = "auto" { didSet { prefs.set(theme,forKey:"theme") } }
    @Published var fontScale = 1.0 { didSet { prefs.set(fontScale,forKey:"fontScale") } }
    @Published var opacity = 1.0 { didSet { prefs.set(opacity,forKey:"opacity") } }
    @Published var keepHistory = true { didSet {
        prefs.set(keepHistory,forKey:"keepHistory")
        if !keepHistory { clearHistory() }
    }}
    @Published var glossary: [String:String] = [:] {
        didSet { prefs.set(glossary,forKey:"glossary") }
    }

    private var targets = [Target]()
    private var mode = ScreenMode.window
    private var sessionID = UUID()
    private var work: Task<Void,Never>?
    private var messageTask: Task<Void,Never>?
    private var blenderWarmed = false
    private var wasVisible = false
    private(set) var picking = false
    private var restoreApp: NSRunningApplication?

    init() {
        #if DEBUG
        if CommandLine.arguments.contains("--check-ui") { prefs.removePersistentDomain(forName:"com.haojun.pingyi.uitests") }
        #endif
        prefs.register(defaults:["fontScale":1.0,"opacity":1.0,"delay":2.0,"keepHistory":true,"hotkeysEnabled":true])
        language = prefs.string(forKey:"language") ?? "auto"
        live = prefs.bool(forKey:"live")
        monitor = prefs.string(forKey:"monitor") ?? "pointer"
        delay = max(0.5,prefs.double(forKey:"delay"))
        theme = prefs.string(forKey:"theme") ?? "auto"
        fontScale = prefs.double(forKey:"fontScale")
        opacity = prefs.double(forKey:"opacity")
        hotkeysEnabled = prefs.bool(forKey:"hotkeysEnabled")
        keepHistory = prefs.bool(forKey:"keepHistory")
        glossary = prefs.dictionary(forKey:"glossary") as? [String:String] ?? [:]
        packID = language == "auto" ? "en" : language
    }
    var style: LabelStyle { LabelStyle(theme:theme,size:fontScale,opacity:opacity) }
    var packName: String { Language.find(packID).title+"语言包" }
    var monitorName: String {
        if monitor == "all" { return "所有显示器" }
        return screens.first { String($0.displayID) == monitor }?.localizedName ?? "鼠标所在屏幕"
    }
    var stripTitle: String {
        if let stripMessage { return stripMessage }
        if !showing { return "正在显示原文" }
        guard let latest else { return blenderActive ? "识别 Blender…" : "识别中…" }
        if blenderActive && busy { return "识别中 · \(latest.count) 条" }
        if latest.lines.isEmpty { return "未识别到文字" }
        if latest.count == 0 { return latest.warning != nil ? "查看翻译提示" : "未匹配译文" }
        if blenderActive { return "Blender · \(latest.count) 条" }
        if latest.warning != nil { return "已译 \(latest.count) 条 · 查看提示" }
        return (live ? "实时" : "已译") + " \(latest.count) 条"
    }
    func synchronize() {
        permitted = Capture.permitted
        screens = NSScreen.screens
        checkPack(packID)
    }
    func checkPack(_ code:String) {
        if packID != code { pack = nil }
        packID = code
        Task {
            let current = await translator.status(code)
            if packID == code { pack = current }
        }
    }
    func download(_ code:String? = nil) {
        guard !downloading else { return }
        if let code { checkPack(code) }
        show()
        downloading = true
        configuration = .init(source:.init(identifier:packID),target:Translator.chinese)
    }
    func finishDownload(_ error:Error?) {
        downloading = false
        configuration = nil
        translator.clear()
        checkPack(packID)
        toast(error == nil ? "语言包已就绪，可重新翻译" : "下载未完成，请检查网络并重试")
    }
    func requestPermission() {
        if Capture.permitted || CGRequestScreenCaptureAccess() {
            permitted = true
            toast("已允许屏幕录制")
        } else {
            if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }
    func show(_ page:Page? = nil) {
        if let page { self.page = page; detail = nil; preview = nil }
        NSApp.activate()
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
    }
    func toast(_ text:String) {
        messageTask?.cancel()
        notice = text
        messageTask = Task {
            try? await Task.sleep(for:.seconds(3.6))
            if !Task.isCancelled { self.notice = nil }
        }
    }
    func fail(_ error:Error) {
        stop(restore:false)
        show(.home)
        toast(error.localizedDescription)
    }
    func start(_ mode:ScreenMode) {
        guard !downloading else { return }
        if !Capture.permitted {
            stop(restore:false)
            permitted = false
            show(.settings)
            toast("请先允许屏幕录制，再开始翻译")
            requestPermission()
            return
        }
        let screen = NSScreen.underMouse
        let restore = active || picking ? wasVisible : window?.isVisible == true
        stop(restore:false)
        self.mode = mode
        self.wasVisible = restore
        sessionID = UUID()
        let front = NSWorkspace.shared.frontmostApplication
        restoreApp = front?.processIdentifier == getpid() ? nil : front
        detail = nil
        preview = nil
        window?.orderOut(nil)
        if mode == .display {
            let chosen = screens.first { String($0.displayID) == monitor } ?? screen
            let displays = monitor == "all" ? screens : [chosen].compactMap { $0 }
            begin(displays.map { .display($0.displayID) },screen:chosen)
        } else {
            picking = true
            NSApp.activate()
            picker.show(mode:mode) { [weak self] target in
                guard let self else { return }
                guard let target else { self.stop(restore:self.wasVisible); return }
                self.picking = false
                self.begin([target],screen:NSScreen.underMouse)
            }
        }
    }
    private func begin(_ targets:[Target],screen:NSScreen?) {
        guard !targets.isEmpty, let screen else { fail(CaptureError("未找到显示器")); return }
        self.targets = targets
        if case .window(let windowID) = targets.first,
           let target = Capture.windows().first(where: { $0.id == windowID }),
           let app = NSRunningApplication(processIdentifier:target.pid) {
            app.activate()
        } else if let restoreApp { restoreApp.activate() }
        else if NSApp.isActive { NSApp.hide(nil); NSApp.unhideWithoutActivation() }
        active = true
        overlay.showControls(state:self,screen:screen)
        refresh()
    }
    func refresh() {
        guard active else { return }
        work?.cancel()
        let jobs = targets.map { _ in OCR.Session() }
        let captureTargets = targets
        let choice = language
        busy = true
        work = Task {
            var previous = [Int:Report]()
            var contexts = [Int:[BlenderContext.Surface]]()
            do {
                try await Task.sleep(for:.milliseconds(140))
                repeat {
                    let content = try await Capture.content()
                    try Task.checkCancellation()
                    var updates = [(Int,CaptureFrame,Report)]()
                    var anyBlender = false
                    for (index,target) in captureTargets.enumerated() {
                        let shot = try await Capture.snapshot(target,content:content)
                        try Task.checkCancellation()
                        let context = await shot.blenderContext(content:content)
                        try Task.checkCancellation()
                        anyBlender = anyBlender || context.isBlender
                        if latest == nil && anyBlender && !blenderActive { blenderActive = true }
                        if context.isBlender { overlay.avoidBlenderMenus(in:shot.frame) }
                        if !blenderWarmed && latest == nil && context.isBlender && captureTargets.count == 1 &&
                            (choice == "en" || choice == "auto") {
                            // A cold Vision model can be slow to initialize. Show a local
                            // pass without blocking on the neural model or language pack.
                            let quick = OCR.Session(lanes:Chip.m6 ? 3 : 1,useANE:false,fast:true)
                            if let first = try? await quick.scan(shot.image,source:"en") {
                                let immediate = try await translator.translate(first.lines,choice:"en",glossary:glossary,context:context,localOnly:true)
                                try Task.checkCancellation()
                                if immediate.count > 0 {
                                    latest = immediate
                                    overlay.render([(index,shot,immediate)],style:style)
                                }
                            }
                        }
                        let result = try await jobs[index].scan(shot.image,source:choice)
                        if context.isBlender { blenderWarmed = true }
                        try Task.checkCancellation()
                        if result.processed == 0, contexts[index] == context.surfaces, previous[index] != nil { continue }
                        if !busy { busy = true }
                        let report = try await translator.translate(result.lines,choice:choice,glossary:glossary,context:context)
                        try Task.checkCancellation()
                        updates.append((index,shot,report))
                        previous[index] = report
                        contexts[index] = context.surfaces
                    }
                    if !updates.isEmpty {
                        let reports = captureTargets.indices.compactMap { previous[$0] }
                        guard let first = reports.first else { throw CaptureError("没有可翻译的内容") }
                        let issue = reports.first { $0.warning != nil }
                        let report = Report(lines:reports.flatMap(\.lines),source:issue?.source ?? first.source,warning:issue?.warning,originalChoice:choice)
                        busy = false
                        latest = report
                        if anyBlender != blenderActive { blenderActive = anyBlender }
                        if report.warning != nil && (packID != report.source || pack == nil) { checkPack(report.source) }
                        if !report.lines.isEmpty { remember(record(report,title:mode.rawValue,icon:mode.symbol)) }
                        overlay.render(updates,style:style)
                    }
                    if !live || Task.isCancelled { return }
                    try await Task.sleep(for:.seconds(delay))
                    try Task.checkCancellation()
                } while live && active
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }
    func switchLive() {
        live.toggle()
        if live && !busy { refresh() }
    }
    func toggle() {
        guard active else { return }
        showing.toggle()
        overlay.reveal(showing)
    }
    func stop(restore:Bool) {
        work?.cancel()
        work = nil
        picker.close()
        picking = false
        overlay.close()
        active = false
        busy = false
        showing = true
        latest = nil
        blenderActive = false
        stripMessage = nil
        targets = []
        if restore { show() }
        else if NSApp.isActive && window?.isVisible == false { restoreApp?.activate() }
    }
    func showLatest() {
        guard let latest else { return }
        let item = record(latest,title:mode.rawValue,icon:mode.symbol)
        stop(restore:false)
        show(.home)
        open(item)
    }
    func copyLatest() {
        guard let latest else { return }
        copy(latest.output)
        stripMessage = "已复制"
        Task {
            try? await Task.sleep(for:.seconds(1.3))
            self.stripMessage = nil
        }
    }
    func copy(_ string:String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(string,forType:.string)
        if !active { toast("已复制到剪贴板") }
    }
    func record(_ report:Report,title:String,icon:String) -> Record {
        Record(id:sessionID,date:Date(),title:title,icon:icon,report:report)
    }
    func remember(_ record:Record) {
        guard keepHistory else { return }
        history.removeAll { $0.id == record.id }
        history.insert(record,at:0)
        if history.count > 50 { history.removeLast() }
    }
    func clearHistory() { history.removeAll(); translator.clear() }
    func open(_ item:Record) {
        preview = nil
        detail = item
        checkPack(item.report.source)
    }
    func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importURL(url)
    }
    func importURL(_ url:URL) {
        guard let image = NSImage(contentsOf:url)?.cgImage(forProposedRect:nil,context:nil,hints:nil) else {
            toast("无法读取图片，请更换文件"); return
        }
        process(image:image,title:url.lastPathComponent)
    }
    func paste() {
        let board = NSPasteboard.general
        if let image = NSImage(pasteboard:board)?.cgImage(forProposedRect:nil,context:nil,hints:nil) {
            process(image:image,title:"剪贴板图片")
        } else if let text = board.string(forType:.string), !text.isEmpty {
            process(text:text,title:"剪贴板文本")
        } else { toast("剪贴板中没有图片或文本") }
    }
    func process(image:CGImage? = nil, text:String? = nil, title:String, source:String? = nil) {
        stop(restore:false)
        detail = nil
        preview = nil
        sessionID = UUID()
        busy = true
        let choice = source ?? language
        work = Task {
            do {
                let parts: [Fragment]
                if let image { parts = try await OCR.read(image,source:choice) }
                else {
                    parts = (text ?? "").split(whereSeparator:\.isNewline).map { Fragment(text:String($0),box:.zero) }
                }
                if parts.isEmpty { throw CaptureError(image == nil ? "没有可翻译的文本" : "没有识别到文字，请换一张清晰的图片") }
                let report = try await translator.translate(parts,choice:choice,glossary:glossary)
                try Task.checkCancellation()
                busy = false
                let item = record(report,title:title,icon:image == nil ? "doc.text" : "photo")
                remember(item)
                open(item)
                preview = image
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }
    func exportImage(_ image:CGImage,report:Report) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "屏译汉化图片.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try LabelCanvas.renderPNG(image,lines:report.lines,style:style)
            try data.write(to:url,options:.atomic)
            toast("已导出汉化图片")
        } catch { toast(error.localizedDescription) }
    }
    func export(_ report:Report) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "屏译对照文本.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try report.bilingual.write(to:url,atomically:true,encoding:.utf8); toast("已导出对照文本") }
        catch { toast(error.localizedDescription) }
    }
}
