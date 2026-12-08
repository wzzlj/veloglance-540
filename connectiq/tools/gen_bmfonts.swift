import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// Generates optical-proportional Barlow Bold BMFonts for VeloGlance Edge 540 (246x322 MIP).
// Uses true optical glyph advances (no forced wide tabular chasm around '1') + MIP S-curve sharpening.
struct FontSpec {
    let name: String
    let targetCapPx: Int
    let chars: String
    let extraTracking: Int
}

struct RenderedGlyph {
    let char: Character
    let codePoint: UInt32
    let inkX: Int
    let inkY: Int
    let inkW: Int
    let inkH: Int
    let pixels: [UInt8]
    let rawAdvance: Int
    let drawOriginX: Int
}

func loadFont(url: URL, size: CGFloat) -> CTFont {
    guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
          let desc = descs.first else {
        fatalError("Failed to load font descriptor from \(url.path)")
    }
    return CTFontCreateWithFontDescriptor(desc, size, nil)
}

func rasterizeChar(_ ch: Character, font: CTFont, canvasW: Int, canvasH: Int, baselineY: Int) -> RenderedGlyph {
    let s = String(ch)
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1.0, alpha: 1.0)
    ]
    let attrStr = NSAttributedString(string: s, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attrStr)
    let rawAdv = Int(round(CTLineGetTypographicBounds(line, nil, nil, nil)))
    let originX = 20

    let colorSpace = CGColorSpaceCreateDeviceGray()
    var buffer = [UInt8](repeating: 0, count: canvasW * canvasH)
    buffer.withUnsafeMutableBytes { ptr in
        guard let ctx = CGContext(
            data: ptr.baseAddress,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: canvasW,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { fatalError("Failed to create CGContext") }
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAllowsFontSmoothing(false)
        ctx.setShouldSmoothFonts(false)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: CGFloat(originX), y: CGFloat(canvasH - baselineY))
        CTLineDraw(line, ctx)
    }

    // Crisp MIP-friendly S-curve: eliminates gray sunlight halos while keeping round bowls silky
    for i in 0..<buffer.count {
        let v = buffer[i]
        if v < 60 {
            buffer[i] = 0
        } else if v > 188 {
            buffer[i] = 255
        } else {
            let norm = Double(v - 60) / Double(188 - 60)
            buffer[i] = UInt8(min(255, max(0, Int(round(norm * 255.0)))))
        }
    }

    var minX = canvasW, maxX = -1, minY = canvasH, maxY = -1
    for y in 0..<canvasH {
        let rowOff = y * canvasW
        for x in 0..<canvasW {
            if buffer[rowOff + x] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }

    let codePoint = ch.unicodeScalars.first!.value
    if maxX < minX || maxY < minY {
        return RenderedGlyph(char: ch, codePoint: codePoint, inkX: originX, inkY: 0, inkW: 0, inkH: 0, pixels: [], rawAdvance: max(rawAdv, 4), drawOriginX: originX)
    }

    let inkW = maxX - minX + 1
    let inkH = maxY - minY + 1
    var cropped = [UInt8](repeating: 0, count: inkW * inkH)
    for y in 0..<inkH {
        let srcRow = (minY + y) * canvasW + minX
        let dstRow = y * inkW
        for x in 0..<inkW {
            cropped[dstRow + x] = buffer[srcRow + x]
        }
    }

    return RenderedGlyph(
        char: ch,
        codePoint: codePoint,
        inkX: minX,
        inkY: minY,
        inkW: inkW,
        inkH: inkH,
        pixels: cropped,
        rawAdvance: rawAdv,
        drawOriginX: originX
    )
}

func findPointSizeForCapHeight(url: URL, targetCapPx: Int) -> CGFloat {
    var bestSize = CGFloat(targetCapPx) * 1.40
    var bestDiff = Int.max
    let canvasW = targetCapPx * 3
    let canvasH = targetCapPx * 3
    let baseY = Int(Double(canvasH) * 0.72)

    let low = max(10, Int(Double(targetCapPx) * 1.15))
    let high = Int(Double(targetCapPx) * 1.65)
    for step in low...high {
        let sz = CGFloat(step)
        let f = loadFont(url: url, size: sz)
        let g = rasterizeChar("8", font: f, canvasW: canvasW, canvasH: canvasH, baselineY: baseY)
        let diff = abs(g.inkH - targetCapPx)
        if diff < bestDiff {
            bestDiff = diff
            bestSize = sz
        }
        if diff == 0 { break }
    }
    return bestSize
}

func saveGrayscalePNG(pixels: [UInt8], width: Int, height: Int, to url: URL) {
    let colorSpace = CGColorSpaceCreateDeviceGray()
    let data = Data(pixels)
    guard let provider = CGDataProvider(data: data as CFData),
          let cgImg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
          ) else {
        fatalError("Failed to create CGImage")
    }
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination \(url.path)")
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    if !CGImageDestinationFinalize(dest) {
        fatalError("Failed to finalize PNG \(url.path)")
    }
}

func generateFont(ttfURL: URL, outDir: URL, spec: FontSpec) {
    let ptSize = findPointSizeForCapHeight(url: ttfURL, targetCapPx: spec.targetCapPx)
    let font = loadFont(url: ttfURL, size: ptSize)
    let canvasW = max(140, spec.targetCapPx * 3)
    let canvasH = max(140, spec.targetCapPx * 3)
    let baselineY = Int(Double(canvasH) * 0.72)

    var glyphs: [RenderedGlyph] = []
    for ch in spec.chars {
        glyphs.append(rasterizeChar(ch, font: font, canvasW: canvasW, canvasH: canvasH, baselineY: baselineY))
    }

    let globalMinY = glyphs.map { $0.inkY }.min() ?? 0
    let globalMaxY = glyphs.map { $0.inkY + $0.inkH }.max() ?? spec.targetCapPx
    let topPad = 1
    let bottomPad = 1
    let lineH = (globalMaxY - globalMinY) + topPad + bottomPad
    let base = (baselineY - globalMinY) + topPad

    let pad = 2
    let atlasW = glyphs.reduce(pad) { $0 + $1.inkW + pad }
    let maxGlyphH = glyphs.map { $0.inkH }.max() ?? lineH
    let atlasH = maxGlyphH + pad * 2

    var atlas = [UInt8](repeating: 0, count: atlasW * atlasH)
    var fntLines: [String] = []
    fntLines.append("info face=\"BarlowBold\" size=\(spec.targetCapPx) bold=1 italic=0 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=2,2 outline=0")
    fntLines.append("common lineHeight=\(lineH) base=\(base) scaleW=\(atlasW) scaleH=\(atlasH) pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4")
    fntLines.append("page id=0 file=\"\(spec.name).png\"")
    fntLines.append("chars count=\(glyphs.count)")

    var cursorX = pad
    for g in glyphs {
        let gx = cursorX
        let gy = pad
        for row in 0..<g.inkH {
            let dstOff = (gy + row) * atlasW + gx
            let srcOff = row * g.inkW
            for col in 0..<g.inkW {
                atlas[dstOff + col] = g.pixels[srcOff + col]
            }
        }

        // Optical proportional advance: respects Barlow's own sculpted side-bearings (zero '1' chasm!)
        let lsb = max(1, g.inkX - g.drawOriginX)
        let optAdv = max(g.inkW + lsb + 1, g.rawAdvance) + spec.extraTracking
        let xoff: Int
        let xadv: Int
        if g.char == "1" {
            // Keep '1' naturally compact & optically balanced
            let side = max(2, spec.targetCapPx / 16)
            xoff = side
            xadv = g.inkW + side * 2 + spec.extraTracking
        } else if g.char == "." {
            let side = max(1, spec.targetCapPx / 22)
            xoff = side
            xadv = g.inkW + side * 2
        } else if g.char == "-" || g.char == "+" {
            let side = max(2, spec.targetCapPx / 18)
            xoff = side
            xadv = g.inkW + side * 2
        } else {
            xoff = max(1, (optAdv - g.inkW) / 2)
            xadv = optAdv
        }

        let yoff = (g.inkY - globalMinY) + topPad
        fntLines.append("char id=\(g.codePoint) x=\(gx) y=\(gy) width=\(g.inkW) height=\(g.inkH) xoffset=\(xoff) yoffset=\(yoff) xadvance=\(xadv) page=0 chnl=15")
        cursorX += g.inkW + pad
    }

    let pngURL = outDir.appendingPathComponent("\(spec.name).png")
    let fntURL = outDir.appendingPathComponent("\(spec.name).fnt")
    saveGrayscalePNG(pixels: atlas, width: atlasW, height: atlasH, to: pngURL)
    try! (fntLines.joined(separator: "\n") + "\n").write(to: fntURL, atomically: true, encoding: .utf8)

    let adv8 = glyphs.first(where: { $0.char == "8" })?.rawAdvance ?? 0
    print("Generated \(spec.name): pt=\(Int(ptSize)) capTarget=\(spec.targetCapPx) lineH=\(lineH) adv8=\(adv8) atlas=\(atlasW)x\(atlasH)")
}

let root = URL(fileURLWithPath: "/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq")
let ttfURL = root.appendingPathComponent("tools/fonts/Barlow-Bold.ttf")
let outDir = root.appendingPathComponent("resources/fonts")
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [FontSpec] = [
    FontSpec(name: "barlow_60", targetCapPx: 58, chars: "0123456789-", extraTracking: 1),
    FontSpec(name: "barlow_48", targetCapPx: 46, chars: "0123456789-", extraTracking: 1),
    FontSpec(name: "barlow_42", targetCapPx: 40, chars: "0123456789.-", extraTracking: 1),
    FontSpec(name: "barlow_30", targetCapPx: 28, chars: "0123456789-", extraTracking: 1),
    FontSpec(name: "barlow_22", targetCapPx: 21, chars: "0123456789.+-", extraTracking: 0),
]

for spec in specs {
    generateFont(ttfURL: ttfURL, outDir: outDir, spec: spec)
}
