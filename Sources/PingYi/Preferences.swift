import SwiftUI

struct PreferencesView: View {
    @ObservedObject var state:AppState
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            Text("偏好设置").pageTitle()
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    group("识别与翻译") {
                        row("屏幕录制", "在系统设置中允许「屏译」，按提示退出并重新打开。") {
                            if state.permitted { Label("已授权",systemImage:"checkmark.circle.fill").foregroundStyle(.teal) }
                            else { Button("去授权") { state.requestPermission() }.buttonStyle(ActionStyle(primary:true)) }
                        }
                        Divider()
                        row("原文语言","自动检测不准确时，可指定界面使用的语言。") { LanguageMenu(state:state) }
                        Divider()
                        row(state.packName, Translator.systemSupported ? "系统语言包用于翻译完整句子。内置术语可直接使用。" : "macOS 14 使用本地词库，支持导入和自定义术语。") {
                            if !Translator.systemSupported { Text("仅本地词库") }
                            else if state.pack == .installed { Label("已下载",systemImage:"checkmark.circle.fill").foregroundStyle(.teal) }
                            else if state.pack == .unsupported { Text("系统暂不支持") }
                            else {
                                Button(state.downloading ? "准备中…" : "下载语言包") { state.download() }
                                    .buttonStyle(ActionStyle(primary:true)).disabled(state.downloading || state.pack == nil)
                            }
                        }
                        Divider()
                        row("实时刷新间隔","按设定周期刷新，上一轮完成后再开始下一轮。") {
                            Picker("",selection:$state.delay) {
                                ForEach([0.5,1,2,3,5,10],id:\.self) { d in Text("\(d.formatted()) 秒").tag(d) }
                            }.labelsHidden().frame(width:105)
                        }
                    }
                    group("译文浮层") {
                        row("底色") {
                            Picker("",selection:$state.theme) {
                                Text("自动取色").tag("auto"); Text("浅色").tag("light"); Text("深色").tag("dark")
                            }.labelsHidden().pickerStyle(.segmented).frame(width:212)
                        }
                        Divider()
                        row("字号比例") { adjustment($state.fontScale,0.8...1.5) }
                        Divider()
                        row("背景不透明度") { adjustment($state.opacity,0.45...1) }
                    }
                    group("隐私与快捷键") {
                        row("保留本次翻译记录","仅在内存中保留文本。关闭此项会清空现有列表。") {
                            Toggle("",isOn:$state.keepHistory).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        }
                        Divider()
                        row("全局快捷键",state.shortcutFailures.isEmpty ? "开启后可跨应用操作，组合键见使用指南。" : "以下组合键注册失败  "+state.shortcutFailures.joined(separator:"、")) {
                            Toggle("",isOn:$state.hotkeysEnabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        }
                    }
                }.padding(3)
            }.scrollIndicators(.hidden)
        }
    }
    func group<Content:View>(_ name:String,@ViewBuilder content:()->Content) -> some View {
        VStack(alignment:.leading,spacing:10) {
            Text(name).font(.system(size:15,weight:.semibold))
            VStack(spacing:0,content:content).padding(.horizontal,18).padding(.vertical,3).card()
        }
    }
    func row<Content:View>(_ title:String,_ detail:String? = nil,@ViewBuilder control:()->Content) -> some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.system(size:14,weight:.medium))
                if let detail { Text(detail).font(.system(size:12)).foregroundStyle(Color.secondaryInk).fixedSize(horizontal:false,vertical:true) }
            }
            Spacer()
            control()
        }.padding(.vertical,12)
    }
    func adjustment(_ binding:Binding<Double>,_ limits:ClosedRange<Double>) -> some View {
        HStack(spacing:10) {
            Slider(value:binding,in:limits,step:0.05).frame(width:157)
            Text(binding.wrappedValue.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit().frame(width:42)
        }
    }
}

struct HelpView: View {
    @ObservedObject var state:AppState
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Text("使用指南").pageTitle()
                Spacer()
                Button("试译混音面板") {
                    state.process(image:DynamicsSample.image(),title:"混音面板",source:"en",vocabularyMode:.music)
                }.buttonStyle(ActionStyle())
                Button("试译示例界面") { state.process(image:Sample.image(),title:"示例界面",source:"en") }.buttonStyle(ActionStyle(primary:true))
            }
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Text("全局快捷键").font(.system(size:16,weight:.semibold))
                    VStack(spacing:0) {
                        key("窗口翻译","移到目标窗口上并点击，按 Esc 取消。","W")
                        key("全屏翻译","按所选显示器翻译，也可以一次翻译所有显示器。","S")
                        key("选区翻译","在同一屏幕内拖动框选，松开开始翻译。","R")
                        key("查看原文","按一次隐藏译文，再按一次重新显示。","T")
                        key("结束翻译","关闭浮层并停止刷新。","X")
                    }.padding(.horizontal,18).padding(.vertical,5).card()
                    tip("首次使用","在偏好设置中允许屏幕录制，并下载对应语言包。未下载时仅使用术语库，无法翻译的文字保留原样。导入图片和剪贴板翻译无需屏幕录制权限。")
                    tip("翻译时操作原界面","直接点击译文所在位置即可操作原应用。拖动工具条左侧四个点可移动工具条。界面变化后点刷新，或点播放按钮开启实时翻译。点列表按钮结束翻译并查看原文对照。")
                    tip("音乐制作与专业术语","在主页的术语模式选择「音乐制作」，可覆盖独立插件和截图。工具条刷新会复用没有变化的文字，按住 ⌥ 点击刷新可完整重新识别。")
                    tip("隐私与退出","识别使用本机视觉框架，翻译使用本机词典及系统翻译。图片不写入磁盘。关闭主窗口后仍可从菜单栏使用屏译，按 ⌘Q 完全退出。")
                }.padding(3)
            }
        }
    }
    func key(_ title:String,_ detail:String,_ character:String) -> some View {
        HStack(spacing:12) {
            Text(title).fontWeight(.medium).frame(width:80,alignment:.leading)
            Text(detail).foregroundStyle(Color.secondaryInk)
            Spacer()
            Text("⌥⌘"+character).font(.system(size:13,weight:.medium,design:.rounded))
                .padding(.horizontal,8).padding(.vertical,4).background(Color.side,in:RoundedRectangle(cornerRadius:6))
        }.frame(minHeight:42)
    }
    func tip(_ title:String,_ detail:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.system(size:15,weight:.semibold))
            Text(detail).foregroundStyle(Color.secondaryInk).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
        }
    }
}
