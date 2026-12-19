import XCTest
import CoreGraphics
import Translation
@testable import PingYi

final class CoreTests: XCTestCase {
    func testMenuLabels() {
        XCTAssertEqual(Lexicon.match(" Open   Recent  ", custom:[:]),"打开最近使用的项目")
        XCTAssertEqual(Lexicon.match("Save As... ⌘S",custom:[:]),"另存为… ⌘S")
        XCTAssertEqual(Lexicon.match("FILE Edit Window Help",custom:[:]),"文件  编辑  窗口  帮助")
        XCTAssertEqual(Lexicon.match("Save",custom:["save":"存盘"]),"存盘")
        XCTAssertEqual(Lexicon.match("名前を変更",custom:["名前を変更":"重命名"]),"重命名")
        XCTAssertNil(Lexicon.match("A label outside this glossary",custom:[:]))
        XCTAssertGreaterThan(Lexicon.builtin.count,700)
    }
    func testSelectedScreen() {
        let screen = CGRect(x:-1440,y:420,width:1440,height:920)
        let area = CGRect(x:-1200,y:900,width:700,height:240)
        XCTAssertEqual(Coordinates.local(area,in:screen),CGRect(x:240,y:200,width:700,height:240))
        let quartz = Coordinates.flip(area,height:1080)
        XCTAssertEqual(Coordinates.flip(quartz,height:1080),area)
    }
    func testClassification() {
        XCTAssertFalse(Fragment.isCandidate("这是中文"))
        XCTAssertFalse(Fragment.isCandidate("https://example.org"))
        XCTAssertFalse(Fragment.isCandidate("15:23"))
        XCTAssertTrue(Fragment.isCandidate("Welcome"))
        XCTAssertEqual(Language.source("auto",lines:["保存しますか？"]),"ja")
        XCTAssertEqual(Language.source("auto",lines:["Save"]),"en")
        XCTAssertEqual(Language.source("fr",lines:["Preferences"]),"fr")
    }
    @MainActor func testLocalTranslation() async throws {
        let parts = ["File","Settings","Save","选项","2026"].map { Fragment(text:$0,box:.zero) }
        let result = try await Translator().translate(parts,choice:"en",glossary:["save":"存盘"])
        XCTAssertEqual(result.count,3)
        XCTAssertEqual(result.output,"文件\n设置\n存盘\n选项\n2026")
        XCTAssertTrue(result.bilingual.contains("Save\n存盘"))
        XCTAssertNil(result.warning)
    }
    func testMixedInterface() {
        let labels = ["Here is an English application window","Ready to export your project","ア","я"]
        XCTAssertEqual(Language.source("auto",lines:labels),"en")
        XCTAssertEqual(Language.script("設定を確認"),"ja")
        XCTAssertEqual(Language.script("Object Mode ・"),nil)
        XCTAssertEqual(Language.script("Get Started ア"),nil)
        XCTAssertTrue(Fragment.isCandidate("保存先",language:"ja"))
        XCTAssertFalse(Fragment.isCandidate("⌘X"))
        XCTAssertFalse(Fragment.isCandidate("⌥⌘R"))
        XCTAssertFalse(Fragment.isCandidate("v1.2.3"))
        XCTAssertFalse(Fragment.isCandidate("0 m"))
        XCTAssertTrue(Fragment.isCandidate("Email support@example.com to report a problem"))
    }

    @MainActor func testEnglishStaysAvailableOnMixedScreen() async throws {
        let translator = Translator()
        guard await translator.status("en") == .installed else { throw XCTSkip("No English language pack") }
        let lines = ["Please select a project to continue.","デバイスを設定してください","⌘C","Save Changes","v1.2.3"]
        let report = try await translator.translate(lines.map { Fragment(text:$0,box:.zero) },choice:"auto",glossary:[:])
        XCTAssertEqual(report.originalChoice,"auto")
        XCTAssertTrue(report.lines[0].didTranslate)
        XCTAssertNotNil(report.lines[0].output.range(of:"[一-龥]",options:.regularExpression))
        XCTAssertEqual(report.lines[2].output,"⌘C")
        XCTAssertEqual(report.lines[3].output,"保存更改")
        XCTAssertEqual(report.lines[4].output,"v1.2.3")
    }

    func testVisibleBlenderTerms() {
        let context = BlenderContext(surfaces:[
            .init(bounds:CGRect(x:0,y:0,width:0.2,height:1),blender:false),
            .init(bounds:CGRect(x:0,y:0,width:1,height:1),blender:true)
        ],terms:["object":"物体","transform":"变换","motion paths":"运动路径"])
        XCTAssertFalse(context.contains(CGRect(x:0,y:0,width:0.1,height:0.1)))
        XCTAssertTrue(context.contains(CGRect(x:0.4,y:0,width:0.1,height:0.1)))
        XCTAssertEqual(context.match("Object",custom:[:]),"物体")
        XCTAssertEqual(context.match("Object",custom:["object":"自定义物体"]),"自定义物体")
        XCTAssertEqual(context.match("v Transform",custom:[:]),"▾ 变换")
        XCTAssertEqual(context.match("› Motion Paths",custom:[:]),"› 运动路径")
        XCTAssertEqual(Lexicon.match("Object",custom:[:]),"对象")
        XCTAssertNil(BlenderCatalog.parse(Data(repeating:0,count:48)))
        XCTAssertNil(BlenderCatalog.parse(Data([0xde,0x12,0x04,0x95]+Array(repeating:255,count:40))))
    }

    func testBlenderCatalog() async throws {
        let app = URL(fileURLWithPath:"/Applications/Blender.app")
        guard FileManager.default.fileExists(atPath:app.path) else { throw XCTSkip("Blender unavailable") }
        let catalog = await BlenderCatalog.shared.terms(at:app)
        XCTAssertEqual(catalog["geometry nodes"],"几何节点")
        XCTAssertEqual(catalog["camera"],"摄像机")
        XCTAssertEqual(catalog["viewport display"],"视图显示")
        XCTAssertEqual(catalog["object"],"物体")
    }

    func testTileEdges() {
        let regions = OCR.regions(width:5120,height:2880)
        XCTAssertEqual(regions.count,6)
        XCTAssertEqual(regions.last?.maxY,2880)
        XCTAssertEqual(regions.last?.maxX,5120)
        let a = Fragment(text:"Geometry",box:CGRect(x:0.31,y:0.1,width:0.05,height:0.01))
        let b = Fragment(text:"Geometry Nodes",box:CGRect(x:0.31,y:0.1,width:0.08,height:0.01))
        XCTAssertEqual(OCR.combine([[a],[b]],height:2880).map(\.text),["Geometry Nodes"])
    }
    func testOnlyChangedTilesAreReprocessed() async throws {
        let bitmap = try XCTUnwrap(CGContext(data:nil,width:2560,height:1800,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.setFillColor(gray:1,alpha:1)
        bitmap.fill(CGRect(x:0,y:0,width:2560,height:1800))
        let image = try XCTUnwrap(bitmap.makeImage())
        let session = OCR.Session(lanes:2,useANE:false,fast:true)
        let first = try await session.scan(image,source:"en")
        XCTAssertEqual(first.processed,4)
        let same = try await session.scan(image,source:"en")
        XCTAssertEqual(same.processed,0)
        bitmap.setFillColor(gray:0,alpha:1)
        bitmap.fill(CGRect(x:2490,y:10,width:50,height:25))
        let changed = try await session.scan(XCTUnwrap(bitmap.makeImage()),source:"en")
        XCTAssertEqual(changed.processed,1)
        let reset = try await session.scan(image,source:"en")
        XCTAssertEqual(reset.processed,1)
        let languageChange = try await session.scan(image,source:"fr")
        XCTAssertEqual(languageChange.processed,4)
    }
    func testStableResizeRequestsOneRefresh() {
        var tracker = ResizeTracker()
        let old = CGSize(width:600,height:400)
        let next = CGSize(width:620,height:400)
        let final = CGSize(width:650,height:420)
        XCTAssertEqual(tracker.update(content:old,window:old,now:0),.show)
        XCTAssertEqual(tracker.update(content:old,window:next,now:1),.hide)
        XCTAssertEqual(tracker.update(content:old,window:final,now:1.2),.hide)
        XCTAssertEqual(tracker.update(content:old,window:final,now:1.4),.hide)
        XCTAssertEqual(tracker.update(content:old,window:final,now:1.6),.refresh)
        XCTAssertEqual(tracker.update(content:old,window:final,now:1.9),.hide)
        XCTAssertEqual(tracker.update(content:final,window:final,now:2),.show)
        XCTAssertEqual(tracker.update(content:final,window:old,now:3),.hide)
        XCTAssertEqual(tracker.update(content:final,window:old,now:4),.refresh)
    }

    func testAlignmentIndexKeepsOriginalOrder() {
        let labels = [0.4,0.12,0.7,0.121,0.4].enumerated().map { index,x in
            Fragment(text:"Text",box:CGRect(x:x,y:Double(index)*0.1,width:0.08,height:0.01))
        }
        let gaps = LabelLayout.alignmentGaps(labels)
        XCTAssertEqual(gaps.map { $0*1000 < 3 },[true,true,false,true,true])
        XCTAssertTrue(LabelLayout.alignmentGaps([]).isEmpty)
        XCTAssertEqual(LabelLayout.alignmentGaps([labels[0]]),[.infinity])
    }

    @MainActor func testExplicitLanguagePreservedForRetry() async throws {
        let translator = Translator()
        let report = try await translator.translate([Fragment(text:"Settings",box:.zero)],choice:"en",glossary:[:])
        XCTAssertEqual(report.originalChoice,"en")
        XCTAssertEqual(report.output,"设置")
    }
}
