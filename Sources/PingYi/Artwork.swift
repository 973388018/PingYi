import SwiftUI

extension Color {
    init(hex:UInt32) {
        self.init(red:Double(hex>>16)/255,green:Double(hex>>8&255)/255,blue:Double(hex&255)/255)
    }
    static let accent = Color(hex:0x315ff0)
    static let ink = Color(hex:0x182135)
    static let secondaryInk = Color(hex:0x647087)
    static let subtle = Color(hex:0x8792a6)
    static let rule = Color(hex:0xe3e7ef)
    static let paper = Color(hex:0xf9fafd)
    static let side = Color(hex:0xf0f3f9)
}

struct ModeArtwork: View {
    let mode: ScreenMode
    var tint: Color {
        switch mode {
        case .window: Color(hex:0x487af7)
        case .display: Color(hex:0x14afa1)
        case .region: Color(hex:0x8c64ee)
        }
    }
    var hue: Color {
        switch mode {
        case .window: Color(hex:0xe8f0ff)
        case .display: Color(hex:0xdff7f4)
        case .region: Color(hex:0xf1ebff)
        }
    }
    var gradient: LinearGradient {
        LinearGradient(colors:[tint.opacity(0.68),tint],startPoint:.topLeading,endPoint:.bottomTrailing)
    }
    var body: some View {
        ZStack {
            LinearGradient(colors:[hue.opacity(0.68),hue],startPoint:.topLeading,endPoint:.bottomTrailing)
            Canvas { context,size in
                for row in 0...Int(size.height/12) {
                    for col in 0...Int(size.width/12) {
                        let dot = CGRect(x:CGFloat(col*12+6),y:CGFloat(row*12+5),width:1.25,height:1.25)
                        context.fill(Path(ellipseIn:dot),with:.color(tint.opacity(0.2)))
                    }
                }
            }
            .mask(LinearGradient(colors:[.black,.clear,.black],startPoint:.topLeading,endPoint:.bottomTrailing))
            Group {
                switch mode {
                case .window: windows
                case .display: desktop
                case .region: crop
                }
            }
            .shadow(color:tint.opacity(0.15),radius:6,y:5)
        }
    }
    var windows: some View {
        ZStack {
            RoundedRectangle(cornerRadius:9).fill(gradient).frame(width:100,height:67).offset(x:10,y:-8)
            VStack(spacing:0) {
                HStack(spacing:3) {
                    ForEach(0..<3,id:\.self) { i in
                        Circle().fill(tint.opacity(0.72-Double(i)*0.17)).frame(width:4.5)
                    }
                    Spacer()
                }.padding(.leading,8).frame(height:17)
                Rectangle().fill(tint.opacity(0.14)).frame(height:1)
                HStack(spacing:9) {
                    RoundedRectangle(cornerRadius:4).fill(tint.opacity(0.18)).frame(width:19,height:35)
                    VStack(alignment:.leading,spacing:6) {
                        ForEach([41,52,30],id:\.self) { w in Capsule().fill(tint.opacity(w == 41 ? 0.82:0.26)).frame(width:CGFloat(w),height:4.5) }
                    }
                }.frame(maxHeight:.infinity)
            }
            .frame(width:103,height:70).background(.white,in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).stroke(tint.opacity(0.26)))
            .offset(x:-10,y:7)
            Image(systemName:"cursorarrow").font(.system(size:32,weight:.bold))
                .foregroundStyle(Color(hex:0x2559e2)).shadow(color:.white,radius:1).rotationEffect(.degrees(-6)).offset(x:41,y:31)
        }
    }
    var desktop: some View {
        ZStack {
            RoundedRectangle(cornerRadius:3).fill(gradient).frame(width:21,height:25).offset(y:32)
            Capsule().fill(tint).frame(width:51,height:5).offset(y:43)
            RoundedRectangle(cornerRadius:10).fill(.white).frame(width:123,height:79)
                .overlay(RoundedRectangle(cornerRadius:10).stroke(tint.opacity(0.25))).offset(y:-7)
            ZStack {
                LinearGradient(colors:[Color(hex:0x77dfd0),Color(hex:0x0eaea9)],startPoint:.topLeading,endPoint:.bottomTrailing)
                Ellipse().fill(.white.opacity(0.16)).frame(width:140,height:63).rotationEffect(.degrees(-18)).offset(x:24,y:19)
                Ellipse().fill(tint.opacity(0.47)).frame(width:170,height:65).rotationEffect(.degrees(20)).offset(x:-18,y:31)
                Image(systemName:"globe").font(.system(size:40,weight:.light)).foregroundStyle(.white)
            }.frame(width:112,height:65).clipShape(RoundedRectangle(cornerRadius:6)).offset(y:-9)
        }
    }
    var crop: some View {
        ZStack {
            RoundedRectangle(cornerRadius:8).fill(.white.opacity(0.88)).frame(width:96,height:84)
            VStack(alignment:.leading,spacing:10) {
                ForEach([60,70,54,72,45],id:\.self) { w in
                    Capsule().fill(tint.opacity(0.22)).frame(width:CGFloat(w),height:4)
                }
            }
            RoundedRectangle(cornerRadius:5).fill(Color(hex:0xeee6ff)).frame(width:116,height:38)
                .overlay(RoundedRectangle(cornerRadius:5).stroke(tint,style:StrokeStyle(lineWidth:1.6,dash:[4,3])))
            HStack(spacing:9) {
                Text("A").font(.system(size:22,weight:.bold,design:.rounded))
                Image(systemName:"arrow.right").font(.system(size:12,weight:.bold))
                Text("文").font(.system(size:20,weight:.bold))
            }.foregroundStyle(tint)
            ForEach([-58,58],id:\.self) { x in
                ForEach([-19,19],id:\.self) { y in
                    RoundedRectangle(cornerRadius:2).fill(.white).frame(width:7,height:7)
                        .overlay(RoundedRectangle(cornerRadius:2).stroke(tint,lineWidth:2)).offset(x:CGFloat(x),y:CGFloat(y))
                }
            }
        }
    }
}

struct Sample: View {
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7) {
                ForEach([Color.red,Color.orange,Color.green],id:\.self) { c in Circle().fill(c.opacity(0.8)).frame(width:12) }
                Spacer()
            }.frame(height:44)
            Text("General Settings").font(.system(size:23,weight:.bold)).padding(.bottom,14)
            ForEach(["Launch at Login","Show in Menu Bar","Enable Notifications","Dark Mode"],id:\.self) { label in
                Divider()
                HStack {
                    Text(label).font(.system(size:17))
                    Spacer()
                    let active = label != "Dark Mode"
                    Capsule().fill(active ? Color.accent : Color.gray.opacity(0.4)).frame(width:39,height:23)
                        .overlay(Circle().fill(.white).padding(2).frame(width:23),alignment:active ? .trailing : .leading)
                }.frame(height:46)
            }
            Divider()
            HStack(spacing:12) {
                Spacer()
                Text("Cancel").padding(.horizontal,17).padding(.vertical,7).background(Color.side,in:Capsule())
                Text("Save Changes").foregroundStyle(.white).padding(.horizontal,17).padding(.vertical,7).background(Color.accent,in:Capsule())
            }.font(.system(size:15,weight:.medium)).padding(.vertical,16)
        }.padding(.horizontal,29).frame(width:510).foregroundStyle(Color.ink).background(.white).environment(\.colorScheme,.light)
    }
    @MainActor static func image() -> CGImage? {
        let renderer = ImageRenderer(content:Sample())
        renderer.scale = 2
        return renderer.cgImage
    }
}

// An original test panel for hands-on OCR checks without a DAW or access to the desktop.
struct DynamicsSample:View {
    var threshold = "-18 dB"
    private let mint = Color(hex:0x51dfc1)
    private let violet = Color(hex:0xb7a0ff)
    var body:some View {
        VStack(spacing:21) {
            HStack(spacing:10) {
                Image(systemName:"waveform").font(.system(size:24,weight:.semibold)).foregroundStyle(mint)
                Text("Compressor").font(.system(size:23,weight:.bold))
                Spacer()
                Circle().fill(mint).frame(width:8,height:8)
                Text("Sidechain").font(.system(size:16,weight:.medium))
            }
            VStack(spacing:14) {
                meter("Input",0.85,mint)
                meter("Gain Reduction",0.43,violet)
                meter("Output",0.72,mint)
            }.padding(18).background(Color(hex:0x121822),in:RoundedRectangle(cornerRadius:12))
            HStack(spacing:0) {
                knob("Threshold",threshold,0.36)
                knob("Ratio","4:1",0.62)
                knob("Attack","20 ms",0.23)
                knob("Release","120 ms",0.71)
            }
        }.padding(25).frame(width:555).foregroundStyle(.white).background(Color(hex:0x222934))
    }
    private func meter(_ name:String,_ value:CGFloat,_ tint:Color) -> some View {
        HStack(spacing:13) {
            Text(name).font(.system(size:15,weight:.medium)).frame(width:127,alignment:.leading)
            GeometryReader { geo in
                Capsule().fill(Color.white.opacity(0.11))
                Capsule().fill(tint).frame(width:geo.size.width*value)
            }.frame(height:6)
        }
    }
    private func knob(_ name:String,_ value:String,_ amount:CGFloat) -> some View {
        VStack(spacing:8) {
            Text(name).font(.system(size:16,weight:.medium))
            ZStack {
                Circle().fill(Color(hex:0x303b4c)).padding(6)
                Circle().trim(from:0,to:0.75).stroke(Color.white.opacity(0.12),lineWidth:4)
                Circle().trim(from:0,to:0.75*amount).stroke(mint,style:StrokeStyle(lineWidth:4,lineCap:.round))
                Capsule().fill(.white).frame(width:12,height:3).offset(x:17).rotationEffect(.degrees(270*amount))
            }.frame(width:62,height:62).rotationEffect(.degrees(135))
            Text(value).font(.system(size:15,weight:.medium,design:.monospaced)).foregroundStyle(mint)
        }.frame(maxWidth:.infinity)
    }
    @MainActor static func image(threshold:String = "-18 dB") -> CGImage? {
        let renderer = ImageRenderer(content:DynamicsSample(threshold:threshold))
        renderer.scale = 2
        return renderer.cgImage
    }
}
