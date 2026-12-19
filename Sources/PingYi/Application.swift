import AppKit
import SwiftUI
import Carbon.HIToolbox

@MainActor
final class Hotkeys {
    private var keys:[EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    func register(_ state:AppState) {
        var eventType = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, _ in
            var key = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,
                                    MemoryLayout<EventHotKeyID>.size,nil,&key) == noErr else { return OSStatus(eventNotHandledErr) }
            let id = key.id
            DispatchQueue.main.async { (NSApp.delegate as? PingYiApp)?.performHotkey(Int(id)) }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(),callback,1,&eventType,nil,&handler)
        let codes = [kVK_ANSI_W,kVK_ANSI_S,kVK_ANSI_R,kVK_ANSI_T,kVK_ANSI_X]
        for (id,key) in codes.enumerated() {
            var token:EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(key),UInt32(cmdKey | optionKey),EventHotKeyID(signature:0x50494e59,id:UInt32(id)),
                                            GetApplicationEventTarget(),0,&token)
            if status == noErr, let token { keys.append(token) }
            else { state.shortcutFailures.append("⌥⌘"+["W","S","R","T","X"][id]) }
        }
    }
    func unregister() {
        keys.forEach { UnregisterEventHotKey($0) }
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        keys.removeAll()
    }
}

@main
@MainActor
final class PingYiApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let state = AppState()
    private let hotkeys = Hotkeys()
    private var status: NSStatusItem?
    private var main: NSWindow!
    private var monitor:Any?
    private var displayFrames = [CGDirectDisplayID:CGRect]()

    static func main() {
        let app = NSApplication.shared
        let delegate = PingYiApp()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        let size = NSSize(width:988,height:658)
        main = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        main.title = "屏译"
        main.titlebarAppearsTransparent = true
        main.titleVisibility = .hidden
        main.isReleasedWhenClosed = false
        main.appearance = NSAppearance(named:.aqua)
        main.delegate = self
        main.backgroundColor = .white
        let host = NSHostingView(rootView:RootView(state:state))
        host.sizingOptions = []
        host.safeAreaRegions = []
        main.contentView = host
        main.minSize = NSSize(width:924,height:600)
        main.setContentSize(size)
        main.center()
        state.window = main
        displayFrames = currentFrames
        state.synchronize()
        setupMenus()
        state.toggleHotkeys = { [weak self] enabled in
            guard let self else { return }
            self.hotkeys.unregister()
            self.state.shortcutFailures = []
            if enabled { self.hotkeys.register(self.state) }
        }
        if state.hotkeysEnabled { hotkeys.register(state) }
        state.show()
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self, self.main.isKeyWindow, !(self.main.firstResponder is NSTextView) else { return event }
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command && event.charactersIgnoringModifiers == "v" {
                self.state.paste()
                return nil
            }
            if event.keyCode == 53 && self.state.detail != nil {
                self.state.detail = nil
                self.state.preview = nil
                return nil
            }
            return event
        }
        #if DEBUG
        if CommandLine.arguments.contains("--check-ui") {
            Task { await Diagnostics.run(window:main,state:state) }
        }
        #endif
    }
    func applicationDidBecomeActive(_ notification:Notification) { state.synchronize() }
    private var currentFrames:[CGDirectDisplayID:CGRect] {
        Dictionary(uniqueKeysWithValues:NSScreen.screens.map { ($0.displayID,$0.frame) })
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        let frames = currentFrames
        // macOS also sends this notification for changes that leave the
        // coordinate system intact (e.g. when an app changes presentation).
        if state.active || state.picking, displayFrames != frames { state.stop(restore:true) }
        displayFrames = frames
        state.synchronize()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        openApp()
        return true
    }
    func applicationWillTerminate(_ notification:Notification) {
        state.stop(restore:false)
        hotkeys.unregister()
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
    func setupMenus() {
        let bar = NSMenu()
        func submenu(_ name:String) -> NSMenu {
            let item = bar.addItem(withTitle:name,action:nil,keyEquivalent:"")
            let menu = NSMenu(title:name)
            item.submenu = menu
            return menu
        }
        let app = submenu("屏译")
        app.addItem(withTitle:"关于屏译",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator())
        app.addItem(withTitle:"偏好设置…",action:#selector(settings),keyEquivalent:",").target = self
        app.addItem(withTitle:"隐藏屏译",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出屏译",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file = submenu("文件")
        file.addItem(withTitle:"导入图片…",action:#selector(importImage),keyEquivalent:"o").target = self
        file.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit = submenu("编辑")
        for (name,key,selector) in [("撤销","z",Selector(("undo:"))),("剪切","x",#selector(NSText.cut(_:))),
                                    ("复制","c",#selector(NSText.copy(_:))),("粘贴","v",#selector(NSText.paste(_:))),
                                    ("全选","a",#selector(NSText.selectAll(_:)))] {
            edit.addItem(withTitle:name,action:selector,keyEquivalent:key)
        }
        let translation = submenu("翻译")
        addActions(translation)
        NSApp.mainMenu = bar
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName:"character.bubble",accessibilityDescription:"屏译")
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.toolTip = "屏译"
        let menu = NSMenu()
        menu.addItem(withTitle:"打开屏译",action:#selector(openApp),keyEquivalent:"").target = self
        menu.addItem(.separator())
        addActions(menu)
        menu.addItem(.separator())
        menu.addItem(withTitle:"偏好设置…",action:#selector(settings),keyEquivalent:",").target = self
        menu.addItem(withTitle:"退出屏译",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.menu = menu
        status = item
    }
    func addActions(_ menu:NSMenu) {
        for (id,text) in ["窗口翻译","全屏翻译","选区翻译","切换原文与译文","结束翻译"].enumerated() {
            if id == 3 { menu.addItem(.separator()) }
            let item = menu.addItem(withTitle:text,action:#selector(command(_:)),keyEquivalent:["w","s","r","t","x"][id])
            item.keyEquivalentModifierMask = [.command,.option]
            item.tag = id
            item.target = self
        }
    }
    @objc func openApp() { state.stop(restore:false); state.show() }
    @objc func settings() { state.stop(restore:false); state.show(.settings) }
    @objc func importImage() { state.chooseImage() }
    @objc func command(_ sender:NSMenuItem) { performHotkey(sender.tag) }
    func performHotkey(_ id:Int) {
        switch id {
        case 0...2: state.start(ScreenMode.allCases[id])
        case 3: state.toggle()
        case 4: state.stop(restore:false)
        default: break
        }
    }
}
