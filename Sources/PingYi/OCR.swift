import AppKit
import Vision
import CoreML

enum Chip {
    static let m6:Bool = {
        var bytes = [CChar](repeating:0,count:128)
        var count = bytes.count
        guard sysctlbyname("machdep.cpu.brand_string",&bytes,&count,nil,0) == 0 else { return false }
        return String(cString:bytes).hasPrefix("Apple M6")
    }()
}

// Materialize pixels once. A cropped CGImage can retain its original stride
// all the way to the last row, which is unsafe for some Vision/CI providers.
private final class Raster: @unchecked Sendable {
    let w: Int
    let h: Int
    let stride: Int
    private let context: CGContext
    private let pixels: UnsafeRawPointer
    private static let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

    init(_ image:CGImage) throws {
        w = image.width; h = image.height
        stride = w*4
        guard w > 0, h > 0, w <= 100_000_000/h,
              let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:stride,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:Self.format),
              let base = c.data else { throw CaptureError("图片过大，无法载入。请缩小选区。") }
        context = c
        c.setBlendMode(.copy)
        c.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        pixels = UnsafeRawPointer(base)
    }

    // Compare every pixel, stopping at the first difference from each end.
    // Coordinates here use the same top-left origin as Fragment.box.
    func changedRows(from old:Raster,in rect:CGRect) -> CGRect? {
        let offset = Int(rect.minX)*4, length = Int(rect.width)*4
        func equal(_ y:Int) -> Bool {
            let pos = y*stride + offset
            return memcmp(pixels+pos,old.pixels+pos,length) == 0
        }
        var top = Int(rect.minY), bottom = Int(rect.maxY)
        while top < bottom && equal(top) { top += 1 }
        if top == bottom { return nil }
        while bottom > top+1 && equal(bottom-1) { bottom -= 1 }
        return CGRect(x:rect.minX,y:CGFloat(top),width:rect.width,height:CGFloat(bottom-top))
    }

    func copy(_ rect:CGRect) throws -> CGImage {
        let width = Int(rect.width), height = Int(rect.height)
        guard let tile = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                                   space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:Self.format),
              let base = tile.data else { throw CaptureError("无法为识别区域分配内存") }
        let start = pixels + Int(rect.minY)*stride + Int(rect.minX)*4
        for row in 0..<height { memcpy(base + row*width*4,start + row*stride,width*4) }
        guard let image = tile.makeImage() else { throw CaptureError("无法读取识别区域") }
        return image
    }
}

enum OCR {
    struct Result {
        let lines:[Fragment]
        let processed:Int
        let total:Int
        let scannedPixels:Int
    }

    static func read(_ image:CGImage,source:String) async throws -> [Fragment] {
        try await Session().scan(image,source:source).lines
    }

    // One actor per target. Only the previous frame and its recognized labels
    // are retained. A changed tile is always replaced, including an empty result.
    actor Session {
        private var previous:Raster?
        private var lastSource = ""
        private var chunks = [[Fragment]]()
        private var merged = [Fragment]()
        private struct Job {
            let index:Int
            let area:CGRect
            let replace:CGRect
            let retained:[Fragment]
        }
        private let lanes:Int
        private let useANE:Bool
        private let fast:Bool
        init(lanes:Int = Chip.m6 ? 2 : 1, useANE:Bool = Chip.m6, fast:Bool = false) {
            self.fast = fast
            self.lanes = max(1,lanes)
            self.useANE = useANE
        }

        func scan(_ image:CGImage,source:String,force:Bool = false) async throws -> Result {
            try Task.checkCancellation()
            let raster = try Raster(image)
            let width = raster.w, height = raster.h
            let rects = OCR.regions(width:width,height:height)
            let reuse = !force && lastSource == source && rects.count == chunks.count &&
                previous?.w == width && previous?.h == height
            var updated = reuse ? chunks : [[Fragment]](repeating:[],count:rects.count)
            var dirty = [Job]()
            for (i,tile) in rects.enumerated() {
                if reuse,let previous {
                    guard let rows = raster.changedRows(from:previous,in:tile) else { continue }
                    // A clock, meter readout or short menu need not invalidate an entire 5K
                    // tile. Keep full line width and context above/below for Vision.
                    let affected = rows.insetBy(dx:0,dy:-6).intersection(tile)
                    let normalized = CGRect(x:0,y:affected.minY/CGFloat(height),width:1,
                                            height:affected.height/CGFloat(height))
                    let retained = updated[i].filter { !$0.box.intersects(normalized) }
                    var band = affected
                    for item in updated[i] where item.box.intersects(normalized) {
                        band = band.union(CGRect(x:tile.minX,y:item.box.minY*CGFloat(height),
                            width:tile.width,height:item.box.height*CGFloat(height)))
                    }
                    band = band.insetBy(dx:0,dy:-160).integral.intersection(tile)
                    if band.height < tile.height*0.65 {
                        dirty.append(Job(index:i,area:band,replace:normalized,retained:retained))
                        continue
                    }
                }
                dirty.append(Job(index:i,area:tile,replace:CGRect(x:0,y:0,width:1,height:1),retained:[]))
            }
            guard !dirty.isEmpty else { return Result(lines:merged,processed:0,total:rects.count,scannedPixels:0) }
            let quick = fast
            let ane = useANE && !quick
            try await withThrowingTaskGroup(of:(Int,[Fragment]).self) { group in
                var queue = dirty.makeIterator()
                func enqueue(_ job:Job) {
                    let area = job.area
                    group.addTask {
                        try Task.checkCancellation()
                        return try autoreleasepool {
                            let tile = try raster.copy(area)
                            let parts = try recognize(tile,source:source,ane:ane,fast:quick)
                            let fresh:[Fragment] = parts.compactMap { part in
                                let b = part.box
                                let full = CGRect(x:(area.minX+b.minX*area.width)/CGFloat(width),
                                                  y:(area.minY+b.minY*area.height)/CGFloat(height),
                                                  width:b.width*area.width/CGFloat(width),
                                                  height:b.height*area.height/CGFloat(height))
                                return full.intersects(job.replace) ? Fragment(text:part.text,box:full) : nil
                            }
                            if job.retained.isEmpty { return (job.index,fresh) }
                            let above = job.retained.filter { $0.box.maxY <= job.replace.minY }
                            let below = job.retained.filter { $0.box.minY >= job.replace.maxY }
                            return (job.index,above+fresh+below)
                        }
                    }
                }
                for _ in 0..<min(lanes,dirty.count) { if let index = queue.next() { enqueue(index) } }
                while let (index,lines) = try await group.next() {
                    updated[index] = lines
                    try Task.checkCancellation()
                    if let next = queue.next() { enqueue(next) }
                }
            }
            try Task.checkCancellation()
            previous = raster
            lastSource = source
            chunks = updated
            merged = OCR.combine(updated,height:height)
            return Result(lines:merged,processed:dirty.count,total:rects.count,
                          scannedPixels:dirty.reduce(0) { $0 + Int($1.area.width*$1.area.height) })
        }
    }

    static func regions(width:Int,height:Int) -> [CGRect] {
        let cols = (width+2099)/2100, rows = (height+1499)/1500
        var result = [CGRect]()
        for row in 0..<rows {
            for col in 0..<cols {
                let left = max(0,width*col/cols-210), top = max(0,height*row/rows-55)
                let right = min(width,width*(col+1)/cols+210), bottom = min(height,height*(row+1)/rows+55)
                result.append(CGRect(x:left,y:top,width:right-left,height:bottom-top))
            }
        }
        return result
    }

    static func combine(_ tiles:[[Fragment]], height:Int) -> [Fragment] {
        guard tiles.count > 1 else { return tiles.first ?? [] }
        var lines = [Fragment]()
        for tile in tiles {
            let prior = lines.count
            for candidate in tile {
                let b = candidate.box
                if let idx = lines[..<prior].firstIndex(where: { item in
                    let overlap = item.box.intersection(b)
                    return !overlap.isNull && overlap.height > min(item.box.height,b.height)*0.6 &&
                        overlap.width > min(item.box.width,b.width)*0.65
                }) {
                    if lines[idx].text.count < candidate.text.count { lines[idx] = candidate }
                } else { lines.append(candidate) }
            }
        }
        return lines.sorted { a,b in
            let l = Int(a.box.midY*CGFloat(height)/15), r = Int(b.box.midY*CGFloat(height)/15)
            return l == r ? a.box.minX < b.box.minX : l < r
        }
    }

    private static func recognize(_ image:CGImage,source:String,ane:Bool,fast:Bool = false) throws -> [Fragment] {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.001
        let supported = try request.supportedRecognitionLanguages()
        let codes = source == "auto" ? ["en-US","zh-Hans","ja-JP","ko-KR","fr-FR","de-DE","es-ES"] : [Language.find(source).ocr,"en-US"]
        var languages = [String]()
        for code in codes where supported.contains(code) && !languages.contains(code) { languages.append(code) }
        request.recognitionLanguages = languages
        request.automaticallyDetectsLanguage = source == "auto" && !fast
        if ane, let devices = try? request.supportedComputeStageDevices[.main],
           let device = devices.first(where: { if case .neuralEngine = $0 { return true }; return false }) {
            request.setComputeDevice(device,for:.main)
        }
        do { try VNImageRequestHandler(cgImage:image).perform([request]) }
        catch where ane {
            try Task.checkCancellation()
            return try recognize(image,source:source,ane:false)
        }
        try Task.checkCancellation()
        return (request.results ?? []).compactMap { observation -> Fragment? in
            guard let best = observation.topCandidates(1).first, best.confidence >= 0.28 else { return nil }
            let value = best.string.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !value.isEmpty else { return nil }
            if value.count <= 6 && value.allSatisfy({ "•●○◦oO◎· ".contains($0) }) { return nil }
            let b = observation.boundingBox
            return Fragment(text:value,box:CGRect(x:b.minX,y:1-b.maxY,width:b.width,height:b.height))
        }
    }
}
