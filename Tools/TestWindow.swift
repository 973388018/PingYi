// A separate process gives screen-capture integration tests their own harmless target.
import AppKit

final class FixtureView:NSView {
    override func draw(_ dirtyRect:NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        for (i,title) in ["General Settings","Launch at Login","Show in Menu Bar","Enable Notifications","Dark Mode","Save Changes"].enumerated() {
            title.draw(at:CGPoint(x:45,y:bounds.height-CGFloat(i)*54-72),
                       withAttributes:[.font:NSFont.systemFont(ofSize:i == 0 ? 26 : 19,weight:.medium),.foregroundColor:NSColor.black])
        }
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.screens.last!
let frame = CGRect(x:screen.frame.midX-255,y:screen.frame.midY-191,width:510,height:382)
let window = NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
window.contentView = FixtureView(frame:.init(origin:.zero,size:frame.size))
window.setFrame(frame,display:true)
window.orderFrontRegardless()
let observer = DistributedNotificationCenter.default().addObserver(
    forName:Notification.Name("PingYiFixture.resize"),object:String(getpid()),queue:.main
) { _ in
    let larger = frame.insetBy(dx:-45,dy:-25)
    window.setFrame(larger,display:true)
    window.contentView?.needsDisplay = true
}
RunLoop.current.run(until:Date().addingTimeInterval(130))
