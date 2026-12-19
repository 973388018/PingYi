import SwiftUI
import Translation

struct ActionStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.medium))
            .foregroundStyle(primary ? Color.white : Color.ink)
            .padding(.horizontal,13).frame(height:34)
            .background(primary ? Color.accent : Color.white,in:RoundedRectangle(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).stroke(primary ? .clear : Color.rule))
            .shadow(color:.black.opacity(0.035),radius:2,y:1)
            .opacity(configuration.isPressed ? 0.58:1)
            .contentShape(Rectangle())
    }
}
extension View {
    func card(radius:CGFloat = 15) -> some View {
        self.background(.white,in:RoundedRectangle(cornerRadius:radius))
            .overlay(RoundedRectangle(cornerRadius:radius).stroke(Color.rule))
            .shadow(color:.black.opacity(0.023),radius:4,y:2)
    }
    func pageTitle() -> some View {
        self.font(.system(size:26,weight:.bold)).foregroundStyle(Color.ink)
    }
}

struct RootView: View {
    @ObservedObject var state: AppState
    var body: some View {
        HStack(spacing:0) {
            sidebar.frame(width:196).background(Color.side)
            Rectangle().fill(Color.rule).frame(width:1)
            ZStack {
                if let item = state.detail {
                    DetailView(state:state,item:item).id(item.id)
                } else {
                    switch state.page {
                    case .home: HomeView(state:state)
                    case .history: HistoryView(state:state)
                    case .glossary: GlossaryView(state:state)
                    case .settings: PreferencesView(state:state)
                    case .help: HelpView(state:state)
                    }
                }
            }.padding(.horizontal,34).padding(.top,44).padding(.bottom,29)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .overlay {
            if state.busy && !state.active {
                ZStack {
                    Color.ink.opacity(0.13)
                    HStack(spacing:15) {
                        ProgressView().controlSize(.small)
                        Text("正在识别与翻译…")
                        Button("取消") { state.stop(restore:false) }.buttonStyle(.plain).foregroundStyle(Color.accent)
                    }.padding(20).card()
                }
            }
        }
        .overlay(alignment:.bottom) {
            if let notice = state.notice {
                Text(notice).font(.system(size:13,weight:.medium)).foregroundStyle(.white)
                    .padding(.horizontal,20).padding(.vertical,11).background(Color.ink.opacity(0.94),in:Capsule())
                    .padding(.bottom,20).onTapGesture { state.notice = nil }
            }
        }
        .tint(Color.accent)
        .environment(\.colorScheme,.light)
        .environment(\.locale,Locale(identifier:"zh-Hans"))
        .ignoresSafeArea()
        .background {
            if #available(macOS 15.0, *) {
                if let code = state.downloadCode {
                    Color.clear.frame(width:1,height:1)
                        .translationTask(source:.init(identifier:code),target:Translator.chinese) { session in
                            do { try await session.prepareTranslation(); state.finishDownload(nil) }
                            catch { state.finishDownload(error) }
                        }.id(code)
                }
                if Translator.useRelay && !state.active {
                    TranslationHost(relay:state.translator.relay)
                }
            }
        }
        .dropDestination(for:URL.self) { urls,_ in
            guard let url = urls.first, url.isFileURL else { return false }
            state.importURL(url)
            return true
        }
    }

    var sidebar: some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:10) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:48,height:48)
                Text("屏译").font(.system(size:22,weight:.bold)).tracking(1)
            }.padding(.leading,8).padding(.top,48).padding(.bottom,26)
            ForEach([Page.home,.history,.glossary],id:\.self) { nav($0) }
            Spacer()
            VStack(spacing:15) {
                Button { state.permitted ? state.show(.settings) : state.requestPermission() } label: {
                    status("rectangle.inset.filled.and.person.filled","屏幕录制",state.permitted ? "已授权":"去授权",state.permitted)
                }
                Button {
                    if state.pack == .supported { state.download() }
                    else { state.show(.settings) }
                } label: {
                    status("character.book.closed",state.packName,
                           !Translator.systemSupported ? "仅词库" : state.downloading ? "下载中" : state.pack == .installed ? "就绪" : state.pack == .supported ? "下载" : "查看",
                           state.pack == .installed)
                }.disabled(state.downloading)
            }.buttonStyle(.plain).padding(.horizontal,10).padding(.bottom,13)
            Rectangle().fill(Color.rule).frame(height:1).padding(.horizontal,8).padding(.bottom,11)
            nav(.settings)
            nav(.help)
        }.padding(.horizontal,14).padding(.bottom,21)
    }
    func nav(_ page:Page) -> some View {
        let selected = state.page == page
        return Button {
            state.page = page
            state.detail = nil
            state.preview = nil
        } label: {
            HStack(spacing:12) {
                Image(systemName:page.icon).font(.system(size:16,weight:.medium)).frame(width:21)
                Text(page.rawValue).font(.system(size:14,weight:selected ? .semibold:.medium))
                Spacer()
            }.padding(.leading,14).frame(height:42)
                .foregroundStyle(selected ? Color.accent : Color(hex:0x4e5b70))
                .background(selected ? Color(hex:0xdfe8ff) : Color.clear,in:RoundedRectangle(cornerRadius:10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    func status(_ icon:String,_ title:String,_ value:String,_ ready:Bool) -> some View {
        HStack(spacing:7) {
            Image(systemName:icon).frame(width:16)
            Text(title).lineLimit(1).minimumScaleFactor(0.82)
            Spacer(minLength:0)
            Text(value).fontWeight(.medium).foregroundStyle(ready ? Color(hex:0x159378) : Color.accent)
        }.font(.system(size:12)).foregroundStyle(Color.secondaryInk).contentShape(Rectangle())
    }
}

struct HomeView: View {
    @ObservedObject var state: AppState
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                Text("屏幕翻译").pageTitle()
                Spacer()
                Button { state.chooseImage() } label: { Label("导入图片",systemImage:"photo") }.help("打开本地图片  ⌘O")
                Button { state.paste() } label: { Label("剪贴板翻译",systemImage:"doc.on.clipboard") }.help("识别剪贴板中的文本或图片  ⌘V")
            }.buttonStyle(ActionStyle())
            HStack(spacing:16) {
                ForEach(ScreenMode.allCases,id:\.self) { mode in
                    ModeCard(state:state,mode:mode)
                }
            }.frame(height:226).padding(.top,26)
            options.padding(.top,18)
            HStack {
                Text("最近翻译").font(.system(size:17,weight:.semibold))
                Spacer()
                Button { state.page = .history } label: {
                    HStack(spacing:4) { Text("查看全部"); Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)) }
                }.buttonStyle(.plain).foregroundStyle(Color.secondaryInk)
            }.padding(.top,30).padding(.bottom,14)
            if state.history.isEmpty {
                VStack(spacing:9) {
                    Image(systemName:"text.viewfinder").font(.system(size:30,weight:.light)).foregroundStyle(Color.subtle)
                    Text(state.keepHistory ? "还没有翻译记录" : "本次运行不记录翻译").foregroundStyle(Color.secondaryInk)
                    Button {
                        state.process(image:Sample.image(),title:"示例界面",source:"en")
                    } label: {
                        HStack(spacing:5) { Text("试译示例界面"); Image(systemName:"arrow.right").font(.system(size:11,weight:.semibold)) }
                    }.foregroundStyle(Color.accent).buttonStyle(.plain).help("体验图片识别和翻译，无需屏幕录制权限")
                }.frame(maxWidth:.infinity,maxHeight:.infinity).card()
            } else {
                RecordList(state:state,items:Array(state.history.prefix(5)))
            }
        }
    }

    var options: some View {
        HStack(spacing:16) {
            Image(systemName:"character.bubble").font(.system(size:19,weight:.medium)).foregroundStyle(Color.accent)
            LanguageMenu(state:state)
            Image(systemName:"arrow.right").font(.system(size:14,weight:.medium)).foregroundStyle(Color.subtle)
            Text("简体中文").font(.system(size:14,weight:.medium))
            Spacer(minLength:0)
            Menu {
                Picker("术语模式",selection:$state.vocabulary) {
                    ForEach(VocabularyMode.allCases,id:\.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Label(state.vocabulary.rawValue,systemImage:state.vocabulary == .music ? "waveform":"book.closed")
                    .font(.system(size:13,weight:.medium))
            }.menuStyle(.borderlessButton).fixedSize()
                .help("术语模式会用于屏幕、图片和剪贴板。未识别的插件可手动选择音乐制作。")
            Rectangle().fill(Color.rule).frame(width:1,height:24)
            Image(systemName:"arrow.triangle.2.circlepath").font(.system(size:15,weight:.medium)).foregroundStyle(state.live ? Color.accent : Color.secondaryInk)
            Text("实时翻译").font(.system(size:14,weight:.medium))
            Toggle("",isOn:$state.live).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .help("持续识别界面变化，刷新间隔可在偏好设置中调整")
        }.padding(.horizontal,23).frame(height:66).card()
    }
}

struct LanguageMenu: View {
    @ObservedObject var state:AppState
    var body: some View {
        Menu {
            Picker("原文语言",selection:$state.language) {
                ForEach(Language.all) { l in Text(l.title).tag(l.id) }
            }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing:8) {
                Text(Language.find(state.language).title).font(.system(size:14,weight:.medium))
                Image(systemName:"chevron.down").font(.system(size:10,weight:.semibold)).foregroundStyle(Color.secondaryInk)
            }
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }
}

struct ModeCard: View {
    @ObservedObject var state: AppState
    let mode: ScreenMode
    @State private var hover = false
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            ModeArtwork(mode:mode).frame(height:133).clipped()
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Text(mode.rawValue).font(.system(size:17,weight:.semibold))
                    Spacer(minLength:4)
                    Text("⌥⌘"+mode.shortcut).font(.system(size:12,weight:.medium,design:.rounded))
                        .foregroundStyle(Color.secondaryInk).padding(.horizontal,7).padding(.vertical,3)
                        .background(Color(hex:0xf2f4f8),in:RoundedRectangle(cornerRadius:5))
                }
                if mode == .display {
                    Menu {
                        Picker("目标显示器",selection:$state.monitor) {
                            Text("鼠标所在屏幕").tag("pointer")
                            ForEach(Array(state.screens.enumerated()),id:\.offset) { idx,screen in
                                Text("\(idx+1) · "+screen.localizedName).tag(String(screen.displayID))
                            }
                            Text("所有显示器").tag("all")
                        }.pickerStyle(.inline).labelsHidden()
                    } label: {
                        HStack(spacing:5) {
                            Text(state.monitorName).lineLimit(1)
                            Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))
                        }.font(.system(size:13)).foregroundStyle(Color.secondaryInk)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:154,alignment:.leading)
                } else {
                    Text(mode == .window ? "点选一个应用窗口" : "拖动框选任意区域").foregroundStyle(Color.secondaryInk).font(.system(size:13))
                }
            }.padding(.horizontal,17).frame(maxHeight:.infinity)
        }
        .frame(maxWidth:.infinity)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(hover ? Color.accent.opacity(0.6):Color.rule,lineWidth:hover ? 1.4:1))
        .shadow(color:Color.accent.opacity(hover ? 0.11:0.035),radius:hover ? 10:4,y:4)
        .offset(y:hover ? -2:0).animation(.easeOut(duration:0.15),value:hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.start(mode) }
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { state.start(mode) }
    }
}
