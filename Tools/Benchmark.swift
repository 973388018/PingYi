import AppKit

// Run against an English Blender screenshot supplied on the command line.
@main struct Benchmark {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let u = URL(fileURLWithPath:CommandLine.arguments[1])
        let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(u as CFURL,nil)!,0,nil)!
        let path = URL(fileURLWithPath:"/Applications/Blender.app")
        let terms = await BlenderCatalog.shared.terms(at:path)
        let context = BlenderContext(surfaces:[.init(bounds:CGRect(x:0,y:0,width:1,height:1),blender:true)],terms:terms)
        print("M6",Chip.m6,"Frame",img.width,img.height,"Blender terms",terms.count)
        let translator = Translator()
        for (workers,src,useANE) in [(1,"auto",false),(1,"auto",false),(2,"auto",true),(3,"auto",true),(2,"en",true),(3,"en",true),(4,"en",true),(1,"en",true),(3,"en",true),(3,"auto",true)] {
            let session = OCR.Session(lanes:workers,useANE:useANE)
            let t = Date()
            let output = try await session.scan(img,source:src)
            let afterOCR = Date()
            let report = try await translator.translate(output.lines,choice:"auto",glossary:[:],context:context)
            let beforeIdle = Date()
            let next = try await session.scan(img,source:src)
            let end = Date()
            print("TEST",src,workers,useANE,"read",output.lines.count,"translated",report.count,
                  "OCR ms",Int(afterOCR.timeIntervalSince(t)*1000),"translation ms",Int(beforeIdle.timeIntervalSince(afterOCR)*1000),
                  "idle ms",Int(end.timeIntervalSince(beforeIdle)*1000),"changed",next.processed)
            if workers == 1 {
                let standard = try await translator.translate(output.lines,choice:"auto",glossary:[:])
                print("Without Blender terminology",standard.count)
                print(report.lines.map { $0.text + ($0.didTranslate ? "→"+$0.output:"") }.joined(separator:" | "))
            }
            fflush(stdout)
        }
    }
}
