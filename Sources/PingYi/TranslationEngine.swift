import AppKit
import Vision
import Translation
import SwiftUI
import NaturalLanguage

struct Language: Identifiable, Equatable {
    let id: String
    let title: String
    let ocr: String
    init(_ id: String, _ title: String, _ ocr: String) {
        self.id = id
        self.title = title
        self.ocr = ocr
    }
    static let all = [
        Language("auto", "自动检测", "en-US"), Language("en", "英语", "en-US"),
        Language("ja", "日语", "ja-JP"), Language("ko", "韩语", "ko-KR"),
        Language("fr", "法语", "fr-FR"), Language("de", "德语", "de-DE"),
        Language("es", "西班牙语", "es-ES"), Language("it", "意大利语", "it-IT"),
        Language("pt", "葡萄牙语", "pt-BR"), Language("ru", "俄语", "ru-RU"),
        Language("nl", "荷兰语", "nl-NL"), Language("tr", "土耳其语", "tr-TR"),
        Language("th", "泰语", "th-TH"), Language("vi", "越南语", "vi-VT"),
        Language("ar", "阿拉伯语", "ar-SA"), Language("id", "印度尼西亚语", "id-ID"),
        Language("pl", "波兰语", "pl-PL")
    ]
    static func find(_ code: String) -> Language { all.first { $0.id == code } ?? all[1] }
    // Route non-Latin labels separately. A misread icon in one corner of
    // a display must not change the translation language of every other line.
    static func script(_ text:String) -> String? {
        var latin = 0, counts = [String:Int]()
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            switch scalar.value {
            case 0x3041...0x3096,0x30a1...0x30fa: counts["ja",default:0] += 1
            case 0xac00...0xd7af: counts["ko",default:0] += 1
            case 0x400...0x52f: counts["ru",default:0] += 1
            case 0x600...0x6ff: counts["ar",default:0] += 1
            case 0xe00...0xe7f: counts["th",default:0] += 1
            case 65...0x024f: latin += 1
            default: continue
            }
        }
        if let most = counts.max(by: { $0.value < $1.value }), most.value*2 > latin { return most.key }
        return nil
    }

    static func source(_ choice:String,lines:[String]) -> String {
        guard choice == "auto" else { return choice }
        let candidates = lines.prefix(150).filter { script($0) == nil }
        if candidates.isEmpty, let first = lines.first { return script(first) ?? "en" }
        let text = candidates.joined(separator:"\n")
        guard text.count > 15 else { return "en" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        if let detected = recognizer.dominantLanguage,
           let score = recognizer.languageHypotheses(withMaximum:1)[detected], score > 0.65,
           ["fr","de","es","it","pt","nl","tr","vi","id","pl"].contains(detected.rawValue) { return detected.rawValue }
        return "en"
    }
}

struct Fragment:Equatable {
    let text: String
    // Normalized coordinates, origin at the top left of the captured image.
    let box: CGRect
    var translated: String? = nil
    var didTranslate: Bool { translated != nil && translated != text }
    var output: String { translated ?? text }

    static func isCandidate(_ text: String, language:String = "auto") -> Bool {
        let trimmed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if !trimmed.contains(where: \.isWhitespace) && (trimmed.contains("://") || trimmed.hasPrefix("www.") || trimmed.contains("@")) { return false }
        let visible = trimmed.unicodeScalars.filter { scalar in
            CharacterSet.letters.contains(scalar) && (language == "ja" || !(0x3400...0x9fff).contains(scalar.value))
        }
        // Skip axis names, numeric measurements, version numbers and key equivalents.
        guard !visible.isEmpty else { return false }
        if visible.count == 1, let first = visible.first, first.isASCII { return false }
        if trimmed.first.map({ "⌘⌥⌃⇧".contains($0) }) == true && !trimmed.contains(" ") { return false }
        if trimmed.first?.isNumber == true && ["px","cm","mm","km","kg","gb","mb","kb","hz","fps","ms"].contains(String(String.UnicodeScalarView(visible)).lowercased()) { return false }
        return true
    }
}

struct Report {
    var lines: [Fragment]
    var source: String
    var warning: String?
    var originalChoice: String = "auto"
    var count: Int { lines.filter(\.didTranslate).count }
    var bilingual: String { lines.map { $0.didTranslate ? $0.text+"\n"+$0.output : $0.text }.joined(separator:"\n\n") }
    var output: String { lines.map(\.output).joined(separator:"\n") }
}

enum PackState { case installed, supported, unsupported, dictionaryOnly }

// macOS 15 supplies a session only inside a SwiftUI translationTask. Keep the
// work inside that closure, scope each request to one view, and always finish
// the waiting caller, including when the user closes the overlay.
@available(macOS 15.0, *)
@MainActor
final class TranslationRelay:ObservableObject {
    struct Request {
        let id:UUID
        let language:String
        let run:@MainActor (TranslationSession) async throws -> String?
    }
    @Published private(set) var current:Request?
    private var continuation:CheckedContinuation<String?,Error>?
    private var timeout:Task<Void,Never>?
    private var running = false

    func perform(language:String,run:@escaping @MainActor (TranslationSession) async throws -> String?) async throws -> String? {
        try Task.checkCancellation()
        let id = UUID()
        if let previous = current { complete(previous.id,.failure(CancellationError())) }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                self.current = Request(id:id,language:language,run:run)
                self.timeout = Task { [weak self] in
                    do { try await Task.sleep(for:.seconds(30)) } catch { return }
                    self?.complete(id,.success("系统翻译超时，已保留本地术语。请刷新重试。"))
                }
            }
        } onCancel: {
            Task { @MainActor in self.complete(id,.failure(CancellationError())) }
        }
    }

    func execute(_ request:Request,session:TranslationSession) async {
        guard current?.id == request.id, !running else { return }
        running = true
        do {
            let message = try await request.run(session)
            complete(request.id,.success(message))
        } catch {
            complete(request.id,.success("系统翻译暂停，已保留本地术语。请刷新重试。"))
        }
    }

    private func complete(_ id:UUID,_ result:Result<String?,Error>) {
        guard current?.id == id else { return }
        timeout?.cancel()
        timeout = nil
        let waiter = continuation
        continuation = nil
        running = false
        current = nil
        waiter?.resume(with:result)
    }
}

@available(macOS 15.0, *)
struct TranslationHost:View {
    @ObservedObject var relay:TranslationRelay
    var body:some View {
        if let request = relay.current {
            Color.clear.frame(width:1,height:1)
                .translationTask(source:.init(identifier:request.language),target:Translator.chinese) { session in
                    await relay.execute(request,session:session)
                }.id(request.id)
        }
    }
}

@MainActor
final class Translator {
    static let chinese = Locale.Language(identifier:"zh-Hans")
    private var cache = [String:String]()
    // Keep stored properties free of unavailable framework types on macOS 14.
    private var sessions = [String:AnyObject]()
    private var relayStorage:AnyObject?
    @available(macOS 15.0, *)
    var relay:TranslationRelay {
        if let existing = relayStorage as? TranslationRelay { return existing }
        let value = TranslationRelay()
        relayStorage = value
        return value
    }
    static var systemSupported:Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }
    static var useRelay:Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--test-relay") { return true }
        #endif
        if #available(macOS 26.0, *) { return false }
        return systemSupported
    }
    func status(_ code:String) async -> PackState {
        guard #available(macOS 15.0, *) else { return .dictionaryOnly }
        switch await LanguageAvailability().status(from:.init(identifier:code),to:Self.chinese) {
        case .installed: return .installed
        case .supported: return .supported
        default: return .unsupported
        }
    }
    func clear() { cache.removeAll(); sessions.removeAll() }

    func translate(_ items:[Fragment],choice:String,glossary:[String:String],context:ScreenContext = .empty,localOnly:Bool = false) async throws -> Report {
        try Task.checkCancellation()
        var result = items
        var pending = [Int]()
        for i in result.indices {
            let text = result[i].text
            let match:String?
            switch context.domain(at:result[i].box) {
            case .blender:
                match = context.match(text,custom:glossary)
                result[i] = Fragment(text:text,box:context.labelBox(result[i]))
            case .music:
                let label = MusicVocabulary.removingIndicator(result[i])
                result[i] = label
                match = glossary[Lexicon.key(text)] ?? MusicVocabulary.match(label.text,custom:glossary)
            default:
                match = Lexicon.match(text,custom:glossary)
            }
            if let match { result[i].translated = match }
            else if Fragment.isCandidate(text,language:choice) { pending.append(i) }
        }
        if localOnly { return Report(lines:result,source:"en") }
        let base = Language.source(choice,lines:items.map(\.text).filter { Fragment.isCandidate($0,language:choice) })
        let groups = Dictionary(grouping:pending) { i in
            choice == "auto" ? Language.script(items[i].text) ?? base : choice
        }
        var report = Report(lines:result,source:base,originalChoice:choice)
        if cache.count > 3000 { cache.removeAll(keepingCapacity:true) }
        for (source,indices) in groups.sorted(by:{ $0.value.count > $1.value.count }) {
            let prefix = source+"\u{0}"
            var seen = Set<String>()
            let missing = indices.map { items[$0].text }.filter { cache[prefix+$0] == nil && seen.insert($0).inserted }
            if !missing.isEmpty {
                let warning = try await fill(missing,source:source,prefix:prefix)
                if report.warning == nil, let warning {
                    report.warning = warning
                    report.source = source
                }
            }
            for i in indices { report.lines[i].translated = cache[prefix+items[i].text] }
        }
        return report
    }

    private func fill(_ missing:[String],source:String,prefix:String) async throws -> String? {
        guard #available(macOS 15.0, *) else { return "macOS 14 使用本地术语库，未匹配的内容保留原文。" }
        let name = Language.find(source).title
        if sessions[source] == nil {
            let state = await status(source)
            try Task.checkCancellation()
            switch state {
            case .installed:
                if #available(macOS 26.0, *), !Self.useRelay {
                    sessions[source] = TranslationSession(installedSource:.init(identifier:source),target:Self.chinese)
                }
            case .supported: return "下载\(name)语言包可翻译词典以外的内容"
            default: return "系统暂不支持\(name)译中，仅使用词典"
            }
        }
        if let session = sessions[source] as? TranslationSession {
            return try await fillBatch(missing,source:source,prefix:prefix,session:session)
        }
        return try await relay.perform(language:source) { [self] session in
            try await self.fillBatch(missing,source:source,prefix:prefix,session:session)
        }
    }

    @available(macOS 15.0, *)
    private func fillBatch(_ missing:[String],source:String,prefix:String,session:TranslationSession) async throws -> String? {
        var failed = false
        for base in stride(from:0,to:missing.count,by:32) {
            try Task.checkCancellation()
            let batch = missing[base..<min(base+32,missing.count)]
            let requests = batch.map { TranslationSession.Request(sourceText:$0,clientIdentifier:$0) }
            do {
                for try await response in session.translate(batch:requests) {
                    try Task.checkCancellation()
                    let value = response.targetText.trimmingCharacters(in:.whitespacesAndNewlines)
                    if !value.isEmpty { cache[prefix+(response.clientIdentifier ?? response.sourceText)] = value }
                }
            } catch { try Task.checkCancellation() }
            // Isolate rejected requests instead of dropping the rest of this screen.
            for key in batch where cache[prefix+key] == nil {
                try Task.checkCancellation()
                if let value = try? await session.translate(key).targetText, !value.isEmpty {
                    try Task.checkCancellation()
                    cache[prefix+key] = value
                } else { failed = true }
            }
        }
        if failed { sessions[source] = nil; return "系统翻译未完成，部分内容保留原文。" }
        return nil
    }
}
