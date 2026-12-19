import SwiftUI
import UniformTypeIdentifiers

struct GlossaryImport {
    private(set) var terms = [String:String]()
    private(set) var skipped = 0

    init(data:Data, ext:String) throws {
        guard data.count <= 4*1024*1024, var source = String(data:data,encoding:.utf8) else {
            throw CaptureError("请选择 4 MB 以内的 UTF-8 文件")
        }
        if source.first == "\u{feff}" { source.removeFirst() }
        if ext.lowercased() == "json" {
            guard let pairs = try? JSONDecoder().decode([String:String].self,from:Data(source.utf8)) else {
                throw CaptureError("JSON 需要使用原文和中文译文组成的键值对")
            }
            for (key,value) in pairs.sorted(by:{ $0.key < $1.key }) { add(key,value) }
        } else {
            let separator:Character = ext.lowercased() == "tsv" ? "\t" : ","
            for (line,raw) in source.split(whereSeparator:\.isNewline).enumerated() {
                guard let fields = Self.fields(raw,separator:separator), fields.count == 2 else {
                    skipped += 1
                    continue
                }
                if line == 0 && ["原文","source","term"].contains(Lexicon.key(fields[0])) &&
                   ["译文","中文","中文译文","target","translation"].contains(Lexicon.key(fields[1])) { continue }
                add(fields[0],fields[1])
            }
        }
        guard !terms.isEmpty else { throw CaptureError("没有有效术语，请检查格式。CSV 或 TSV 每行应为原文和译文两列。") }
    }

    private mutating func add(_ source:String,_ target:String) {
        let key = Lexicon.key(source), value = target.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !key.isEmpty,!value.isEmpty,terms[key] == nil else { skipped += 1; return }
        terms[key] = value
    }

    // A term occupies one row. Quoted separators and escaped quotes are valid.
    private static func fields(_ line:Substring,separator:Character) -> [String]? {
        var fields = [String](), field = ""
        var quoted = false, closed = false
        var i = line.startIndex
        while i < line.endIndex {
            let ch = line[i]
            i = line.index(after:i)
            if quoted {
                if ch != "\"" { field.append(ch) }
                else if i < line.endIndex, line[i] == "\"" {
                    field.append(ch)
                    i = line.index(after:i)
                } else { quoted = false; closed = true }
            } else if ch == separator {
                if !fields.isEmpty { return nil }
                fields.append(field)
                field = ""
                closed = false
            } else if closed {
                if !ch.isWhitespace { return nil }
            } else if ch == "\"" {
                guard field.isEmpty else { return nil }
                quoted = true
            } else { field.append(ch) }
        }
        return quoted ? nil : fields + [field]
    }

    func merged(with existing:[String:String],replace:Bool) -> [String:String] {
        existing.merging(terms) { old,new in replace ? new : old }
    }
    static func export(_ entries:[String:String]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        return try encoder.encode(entries)
    }
}

struct GlossaryView:View {
    @ObservedObject var state:AppState
    @State private var source = ""
    @State private var target = ""
    @State private var query = ""
    @State private var scope = "全部"
    @State private var category = "全部分类"
    @State private var rows = [TermEntry]()
    private static let builtin:[TermEntry] = MusicVocabulary.entries + BlenderVocabulary.entries +
        Lexicon.builtin.keys.sorted().map { TermEntry(source:$0,target:Lexicon.builtin[$0]!,category:"通用界面",domain:.general) }
    private static let categories = Set(MusicVocabulary.entries.map(\.category)).sorted()
    private var key:String { Lexicon.key(source) }
    private var cleanTarget:String { target.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var canSave:Bool { !key.isEmpty && !cleanTarget.isEmpty }

    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:10) {
                Text("术语库").pageTitle()
                Text("内置 \(Self.builtin.count)  ·  自定义 \(state.glossary.count)")
                    .font(.system(size:13)).foregroundStyle(Color.secondaryInk)
                Spacer()
                Button { importTerms() } label: { Label("导入",systemImage:"square.and.arrow.down") }
                    .buttonStyle(ActionStyle()).help("导入 CSV、TSV 或 JSON")
                Button { exportTerms() } label: { Label("导出",systemImage:"square.and.arrow.up") }
                    .buttonStyle(ActionStyle()).disabled(state.glossary.isEmpty).help("导出自定义术语为 JSON")
            }
            Text("点选词条即可调整译法。自定义术语用于所有应用，优先于专业词库。")
                .font(.system(size:13)).foregroundStyle(Color.secondaryInk)
            HStack(spacing:12) {
                TextField("原文，如 Sidechain",text:$source)
                Image(systemName:"arrow.right").foregroundStyle(Color.subtle)
                TextField("中文译文，如 侧链",text:$target).onSubmit { save() }
                Button(state.glossary[key] == nil ? "添加术语":"更新术语") { save() }
                    .buttonStyle(ActionStyle(primary:true)).disabled(!canSave).opacity(canSave ? 1:0.6)
            }.textFieldStyle(.roundedBorder).controlSize(.large).padding(15).card()
            HStack(spacing:12) {
                Picker("词库",selection:$scope) {
                    ForEach(["全部","音乐制作","Blender","通用界面","自定义"],id:\.self) { Text($0) }
                }.pickerStyle(.segmented).labelsHidden()
                if scope == "音乐制作" {
                    Picker("音乐分类",selection:$category) {
                        ForEach(["全部分类"] + Self.categories,id:\.self) { Text($0) }
                    }.labelsHidden().frame(width:152)
                }
            }
            VStack(spacing:0) {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(Color.subtle)
                    TextField("搜索原文、译文或分类",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                    }
                    Text("\(rows.count) 条").font(.caption).foregroundStyle(Color.secondaryInk)
                }.padding(.vertical,12)
                Divider()
                if rows.isEmpty {
                    Text(scope == "自定义" && query.isEmpty ? "添加或导入术语后，会在这里显示。" : "当前分类没有匹配的术语")
                        .foregroundStyle(Color.secondaryInk).frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing:0) {
                            ForEach(rows) { entry in
                                row(entry)
                                Divider()
                            }
                        }
                    }.id(scope+category+query)
                }
            }.padding(.horizontal,16).frame(maxWidth:.infinity,maxHeight:.infinity).card()
        }
        .onAppear { updateRows() }
        .onChange(of:query) { updateRows() }
        .onChange(of:scope) { updateRows() }
        .onChange(of:category) { updateRows() }
        .onChange(of:state.glossary) { updateRows() }
    }

    private func updateRows() {
        let q = Lexicon.key(query)
        let custom = state.glossary.keys.sorted().map {
            TermEntry(source:$0,target:state.glossary[$0]!,category:"自定义",domain:.automatic)
        }
        rows = (custom + Self.builtin).filter { item in
            let name = item.domain == .automatic ? "自定义" : item.domain.rawValue
            guard scope == "全部" || scope == name else { return false }
            if scope == "音乐制作", category != "全部分类", item.category != category { return false }
            return q.isEmpty || item.source.localizedCaseInsensitiveContains(q) ||
                item.target.localizedCaseInsensitiveContains(q) || item.category.localizedCaseInsensitiveContains(q)
        }
    }

    private func row(_ entry:TermEntry) -> some View {
        let custom = entry.domain == .automatic
        let override = custom ? nil : state.glossary[Lexicon.key(entry.source)]
        return HStack(spacing:10) {
            Button {
                source = entry.source
                target = override ?? entry.target
            } label: {
                HStack(spacing:10) {
                    Text(entry.source).frame(maxWidth:.infinity,alignment:.leading)
                    Text(override ?? entry.target).frame(maxWidth:.infinity,alignment:.leading)
                    Text(override != nil ? "已自定义" : entry.category).font(.caption)
                        .foregroundStyle(custom || override != nil ? Color.accent : Color.secondaryInk)
                        .frame(width:112,alignment:.trailing)
                }.lineLimit(1).contentShape(Rectangle())
            }.help(entry.source+" → "+entry.target)
            if custom {
                Button { state.glossary.removeValue(forKey:entry.source) } label: {
                    Image(systemName:"trash").frame(width:18)
                }.help("删除自定义术语，恢复默认译法")
            } else { Color.clear.frame(width:18,height:1) }
        }.buttonStyle(.plain).frame(height:40)
    }

    private func save() {
        guard canSave else { return }
        state.glossary[key] = cleanTarget
        source = ""; target = ""; query = ""; scope = "自定义"
        state.toast("术语已保存，下次翻译生效")
    }

    private func importTerms() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json,.commaSeparatedText,.tabSeparatedText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let batch = try GlossaryImport(data:Data(contentsOf:url,options:.mappedIfSafe),ext:url.pathExtension)
            let existing = state.glossary
            let fresh = batch.terms.keys.filter { existing[$0] == nil }.count
            let conflicts = batch.terms.filter { existing[$0.key] != nil && existing[$0.key] != $0.value }.count
            let prompt = NSAlert()
            prompt.messageText = "导入自定义术语"
            prompt.informativeText = "新增 \(fresh) 条，译法冲突 \(conflicts) 条，重复或无效行 \(batch.skipped) 条。文件内同名词条保留第一条。"
            prompt.addButton(withTitle:conflicts > 0 ? "仅导入新词" : "导入")
            prompt.addButton(withTitle:"取消")
            if conflicts > 0 { prompt.addButton(withTitle:"导入并覆盖冲突") }
            let choice = prompt.runModal()
            guard choice == .alertFirstButtonReturn || choice == .alertThirdButtonReturn else { return }
            let replace = choice == .alertThirdButtonReturn
            state.glossary = batch.merged(with:existing,replace:replace)
            source = ""; target = ""; query = ""; scope = "自定义"
            state.toast("已导入 \(fresh + (replace ? conflicts : 0)) 条术语")
        } catch { state.toast(error.localizedDescription) }
    }

    private func exportTerms() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "屏译自定义术语.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try GlossaryImport.export(state.glossary).write(to:url,options:.atomic)
            state.toast("已导出 \(state.glossary.count) 条自定义术语")
        } catch { state.toast(error.localizedDescription) }
    }
}
