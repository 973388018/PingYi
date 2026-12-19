import Foundation

/// A Blender window can share a display with other applications. Only use its
/// terminology for text whose centre is on the visible part of that window.
struct BlenderContext {
    struct Surface:Equatable {
        let bounds: CGRect
        let blender: Bool
    }
    static let identifier = "org.blenderfoundation.blender"
    let surfaces: [Surface]
    let terms: [String:String]
    var isBlender: Bool { surfaces.contains(where: \.blender) }
    var fillsTarget: Bool {
        guard let first = surfaces.first else { return false }
        return first.blender && first.bounds.width*first.bounds.height > 0.7
    }
    static let empty = BlenderContext(surfaces:[],terms:[:])

    func contains(_ box: CGRect) -> Bool {
        let p = CGPoint(x:box.midX,y:box.midY)
        return surfaces.first { $0.bounds.contains(p) }?.blender == true
    }

    func match(_ label:String,custom:[String:String]) -> String? {
        let key = Lexicon.key(label)
        if let value = custom[key] { return value }
        if key.hasPrefix("untitled - blender") || key.hasPrefix("untitled — blender") {
            return "未命名" + label.dropFirst("Untitled".count)
        }
        if key.contains("blender ") && (label.contains(" - ") || label.contains(" — ")) { return label }
        if key == "to file" { return custom["file"] ?? terms["file"] ?? "文件" }
        if key == "coptions" { return "选项" }
        if key == "add" { return "添加" }
        if let value = terms[key] { return value }

        // Blender draws disclosure triangles, icons and counters next to its text.
        // Normalize these before trying to split a row into adjacent commands.
        var tokens = label.split(whereSeparator:\.isWhitespace).map(String.init)
        let down = ["v","V","∨","▼","▾","⌄"]
        let right = [">","›","»","▸","▹","〉"]
        var prefix = "", suffix = ""
        if tokens.count > 1, let last = tokens.last, down.contains(last) {
            tokens.removeLast()
            suffix = " ▾"
        }
        if tokens.count > 1, let first = tokens.first {
            let counter = first.first == "(" && first.last == ")"
            if down.contains(first) { prefix = "▾ "; tokens.removeFirst() }
            else if right.contains(first) { prefix = "› "; tokens.removeFirst() }
            else if counter { prefix = first+" "; tokens.removeFirst() }
            else if ["1","|","I","0","O","Q","∞","©","◉","•","J","14,"].contains(first) {
                tokens.removeFirst()
            }
        }
        let text = tokens.joined(separator:" ")
        if let matched = Lexicon.match(text,custom:custom,domain:terms) {
            return prefix+matched+suffix
        }
        // Unknown, very short runs on a Blender toolbar tend to be icons,
        // axis markers or key equivalents. Keep their original appearance.
        if text.count <= 3 && text.unicodeScalars.allSatisfy({ $0.isASCII }) { return label }
        return nil
    }

    func labelBox(_ line:Fragment) -> CGRect {
        let key = Lexicon.key(line.text)
        let box = line.box
        // Keep the Blender logo and transform orientation glyph clickable
        // and visible when Vision groups them with the adjacent command.
        let fraction:CGFloat
        if key == "to file" { fraction = 0.43 }
        else if key == "14, global v" { fraction = 0.24 }
        else { return box }
        return CGRect(x:box.minX+box.width*fraction,y:box.minY,width:box.width*(1-fraction),height:box.height)
    }
}

/// Read the installed application's GNU gettext translations in place.
/// No extraction to disk and no modification of Blender's preferences.
actor BlenderCatalog {
    static let shared = BlenderCatalog()
    private var loaded: URL?
    private var entries = [String:String]()

    func terms(at app:URL) -> [String:String] {
        if app == loaded { return entries }
        let resources = app.appendingPathComponent("Contents/Resources")
        let versions = (try? FileManager.default.contentsOfDirectory(at:resources,includingPropertiesForKeys:nil)) ?? []
        for version in versions.sorted(by:{ $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }) {
            for locale in ["zh_HANS","zh_CN","zh_Hans"] {
                let path = version.appendingPathComponent("datafiles/locale/"+locale+"/LC_MESSAGES/blender.mo")
                guard let data = try? Data(contentsOf:path,options:.mappedIfSafe), let catalog = Self.parse(data) else { continue }
                loaded = app
                entries = catalog
                return catalog
            }
        }
        return [:]
    }

    static func parse(_ data:Data) -> [String:String]? {
        guard data.count >= 28 else { return nil }
        return data.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) -> [String:String]? in
            func integer(_ i:Int) -> Int { Int(UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:i,as:UInt32.self))) }
            guard integer(0) == 0x950412de else { return nil }
            let count = integer(8), source = integer(12), target = integer(16)
            guard count > 0, count <= 200_000, source+8*count <= bytes.count, target+8*count <= bytes.count else { return nil }
            func read(_ entry:Int) -> String? {
                let len = integer(entry), start = integer(entry+4)
                guard (1...240).contains(len), start+len <= bytes.count else { return nil }
                return String(bytes:bytes[start..<start+len],encoding:.utf8)?.components(separatedBy:"\0").first
            }
            var lookup = [String:String]()
            lookup.reserveCapacity(count/2)
            var ranks = [String:Int]()
            for i in 0..<count {
                guard let raw = read(source+i*8), let value = read(target+i*8), !value.isEmpty,
                      let word = raw.split(separator:"\u{4}").last, word.count >= 2, word != value,
                      !word.contains("%"), !value.contains("%"), !word.contains("\n") else { continue }
                let key = Lexicon.key(String(word))
                let rank = (raw.contains("\u{4}") ? 0 : 2) + (word.first?.isUppercase == true ? 1 : 0)
                if rank > (ranks[key] ?? -1) {
                    lookup[key] = value
                    ranks[key] = rank
                }
            }
            return lookup
        }
    }
}
