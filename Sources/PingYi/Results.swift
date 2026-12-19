import SwiftUI

struct RecordList: View {
    @ObservedObject var state: AppState
    let items:[Record]
    var body: some View {
        ScrollView {
            LazyVStack(spacing:0) {
                ForEach(items) { item in
                    HStack(spacing:14) {
                        Button {
                            state.open(item)
                        } label: {
                            HStack(spacing:14) {
                                Image(systemName:item.icon).foregroundStyle(Color.accent).font(.system(size:16)).frame(width:36,height:36)
                                    .background(Color(hex:0xeaf0ff),in:RoundedRectangle(cornerRadius:9))
                                VStack(alignment:.leading,spacing:5) {
                                    Text(item.title).font(.system(size:14,weight:.medium))
                                    Text(item.report.lines.prefix(4).map(\.output).joined(separator:"   ")).foregroundStyle(Color.secondaryInk)
                                }.lineLimit(1).truncationMode(.tail)
                                Spacer()
                                Text("\(item.report.count) 条译文").foregroundStyle(Color.secondaryInk).fixedSize()
                                Text(item.date,style:.time).foregroundStyle(Color.subtle).fixedSize()
                            }.frame(height:67).contentShape(Rectangle())
                        }
                        Menu {
                            Button("复制译文") { state.copy(item.report.output) }
                            Button("导出对照文本…") { state.export(item.report) }
                            Divider()
                            Button("删除记录",role:.destructive) { state.history.removeAll { $0.id == item.id } }
                        } label: { Image(systemName:"ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }.buttonStyle(.plain)
                    if item.id != items.last?.id { Divider() }
                }
            }.padding(.horizontal,18)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).card()
    }
}

struct HistoryView: View {
    @ObservedObject var state:AppState
    @State private var query = ""
    @State private var confirm = false
    var found: [Record] {
        state.history.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.report.bilingual.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Text("翻译记录").pageTitle()
                Spacer()
                Button("清空记录") { confirm = true }.buttonStyle(ActionStyle()).disabled(state.history.isEmpty)
            }
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.subtle)
                TextField("搜索原文、译文或标题",text:$query).textFieldStyle(.plain)
            }.padding(12).card(radius:10)
            if found.isEmpty {
                Text(query.isEmpty ? "还没有翻译记录" : "未找到匹配的记录").foregroundStyle(Color.secondaryInk)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).card()
            } else { RecordList(state:state,items:found) }
            Label("仅保留本次运行的最近 50 次对照文本，退出后清空。",systemImage:"lock").foregroundStyle(Color.secondaryInk)
        }.alert("清空全部翻译记录？",isPresented:$confirm) {
            Button("取消",role:.cancel) {}
            Button("清空",role:.destructive) { state.clearHistory() }
        }
    }
}

struct GlossaryView: View {
    @ObservedObject var state:AppState
    @State private var key = ""
    @State private var value = ""
    @State private var query = ""
    private var custom:[String] { state.glossary.keys.sorted().filter { matches($0,state.glossary[$0]) } }
    private var builtin:[String] {
        Lexicon.builtin.keys.filter { state.glossary[$0] == nil && matches($0,Lexicon.builtin[$0]) }.sorted()
    }
    private func matches(_ k:String,_ v:String?) -> Bool {
        query.isEmpty || k.localizedCaseInsensitiveContains(query) || v?.localizedCaseInsensitiveContains(query) == true
    }
    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            HStack {
                Text("术语库").pageTitle()
                Spacer()
                Text("内置 \(Lexicon.builtin.count) 条   ·   自定义 \(state.glossary.count) 条").foregroundStyle(Color.secondaryInk)
            }
            Text("优先按自定义术语匹配整条识别结果，忽略英文大小写。点击任意词条可修改译法。")
                .foregroundStyle(Color.secondaryInk)
            HStack(spacing:12) {
                TextField("原文，如 Export",text:$key)
                Image(systemName:"arrow.right").foregroundStyle(Color.subtle)
                TextField("中文译文",text:$value).onSubmit { save() }
                Button(state.glossary[Lexicon.key(key)] == nil ? "添加术语":"更新术语") { save() }
                    .buttonStyle(ActionStyle(primary:true)).disabled(!canSave)
            }.textFieldStyle(.roundedBorder).controlSize(.large).padding(17).card()
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.subtle)
                TextField("搜索术语",text:$query).textFieldStyle(.plain)
            }.padding(12).card(radius:10)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:0) {
                    ForEach(custom,id:\.self) { row($0,state.glossary[$0] ?? "",true) }
                    ForEach(builtin,id:\.self) { row($0,Lexicon.builtin[$0] ?? "",false) }
                }.padding(.horizontal,18)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).card()
        }
    }
    var canSave: Bool { !Lexicon.key(key).isEmpty && !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    func save() {
        guard canSave else { return }
        state.glossary[Lexicon.key(key)] = value.trimmingCharacters(in:.whitespacesAndNewlines)
        key = ""; value = ""; query = ""
        state.toast("术语已保存")
    }
    func row(_ term:String,_ target:String,_ isCustom:Bool) -> some View {
        VStack(spacing:0) {
            HStack(spacing:14) {
                Button { key = term; value = target } label: {
                    HStack {
                        Text(term).frame(maxWidth:.infinity,alignment:.leading)
                        Text(target).frame(maxWidth:.infinity,alignment:.leading)
                        Text(isCustom ? "自定义":"内置").font(.caption).foregroundStyle(isCustom ? Color.accent:Color.subtle)
                    }.lineLimit(1).contentShape(Rectangle())
                }
                if isCustom { Button { state.glossary.removeValue(forKey:term) } label: { Image(systemName:"trash") }.help("删除自定义术语") }
                else { Color.clear.frame(width:14,height:1) }
            }.buttonStyle(.plain).frame(height:41)
            Divider()
        }
    }
}

struct PreviewCanvas:NSViewRepresentable {
    let image: CGImage
    let report:Report
    let style:LabelStyle
    let original: Bool
    func makeNSView(context:Context) -> LabelCanvas { LabelCanvas() }
    func updateNSView(_ view:LabelCanvas,context:Context) {
        view.backgroundImage = image
        view.set(original ? [] : report.lines,image:image,style:style)
    }
}

struct DetailView: View {
    @ObservedObject var state:AppState
    let item: Record
    @State private var tab = 0
    @State private var original = false
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:12) {
                Button {
                    state.detail = nil
                    state.preview = nil
                } label: { Image(systemName:"chevron.left").font(.system(size:17,weight:.semibold)).frame(width:24,height:32) }
                    .buttonStyle(.plain).help("返回")
                Text(item.title).pageTitle().lineLimit(1)
                Spacer()
                if let image = state.preview {
                    Button { state.exportImage(image,report:item.report) } label: { Label("保存图片",systemImage:"photo") }.buttonStyle(ActionStyle())
                }
                Button { state.export(item.report) } label: { Label("导出文本",systemImage:"square.and.arrow.up") }.buttonStyle(ActionStyle())
                Button { state.copy(item.report.output) } label: { Label("复制译文",systemImage:"doc.on.doc") }.buttonStyle(ActionStyle(primary:true))
            }
            HStack {
                Text("识别 \(item.report.lines.count) 条   ·   翻译 \(item.report.count) 条").foregroundStyle(Color.secondaryInk)
                Spacer()
                if state.preview != nil {
                    Picker("显示",selection:$tab) { Text("原位预览").tag(0); Text("对照文本").tag(1) }
                        .pickerStyle(.segmented).labelsHidden().frame(width:180)
                }
            }
            if let warning = item.report.warning {
                HStack {
                    Image(systemName:"exclamationmark.circle")
                    Text(warning)
                    Spacer()
                    if state.pack == .supported {
                        Button("下载语言包") { state.download(item.report.source) }.buttonStyle(.plain)
                            .foregroundStyle(Color.accent).disabled(state.downloading)
                    } else {
                        Button("重新翻译") {
                            state.process(image:state.preview,text:item.report.lines.map(\.text).joined(separator:"\n"),title:item.title,source:item.report.originalChoice)
                        }.buttonStyle(.plain).foregroundStyle(Color.accent)
                    }
                }.padding(12).foregroundStyle(Color(hex:0x855418)).background(Color(hex:0xfff3db),in:RoundedRectangle(cornerRadius:10))
            }
            if let image = state.preview,tab == 0 {
                ZStack {
                    Color.side
                    PreviewCanvas(image:image,report:item.report,style:state.style,original:original)
                        .aspectRatio(CGFloat(image.width)/CGFloat(image.height),contentMode:.fit)
                        .clipShape(RoundedRectangle(cornerRadius:9)).shadow(color:Color.ink.opacity(0.1),radius:12,y:4).padding(26)
                }.clipShape(RoundedRectangle(cornerRadius:14))
                HStack {
                    Text(original ? "原始图片" : "译文已叠加在原图上").foregroundStyle(Color.secondaryInk)
                    Spacer()
                    Button { original.toggle() } label: { Label(original ? "显示译文":"查看原图",systemImage:"eye") }.buttonStyle(ActionStyle())
                }
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0) {
                        ForEach(Array(item.report.lines.enumerated()),id:\.offset) { _,line in
                            HStack(spacing:14) {
                                VStack(alignment:.leading,spacing:7) {
                                    Text(line.text).font(.system(size:14)).foregroundStyle(Color.secondaryInk)
                                    if line.didTranslate { Text(line.output).font(.system(size:15,weight:.medium)) }
                                }.textSelection(.enabled)
                                Spacer()
                                Button { state.copy(line.output) } label: { Image(systemName:"doc.on.doc") }
                                    .buttonStyle(.plain).foregroundStyle(Color.secondaryInk).help("复制此行")
                            }.padding(.vertical,14)
                            Divider()
                        }
                    }.padding(.horizontal,18)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).card()
            }
        }
    }
}
