// [INPUT]: 依赖 tools/fonts/Barlow-Bold.ttf 与 macOS CoreGraphics/CoreText/ImageIO 框架
// [OUTPUT]: 生成 9 套 7.5° 零裁切赛车斜体光学比例 Barlow Bold BMFont 字库与极细抗锯齿斜杠至 resources/fonts/
// [POS]: connectiq/tools 的字体构建脚本，供资源更新时离线执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// Generates 7.5-deg zero-clip motorsport Bold-Italic Barlow BMFonts for Edge 540 (246x322 MIP).
// Enforces Garmin CIQ invariant: xoffset >= 0 && (xoffset + width) <= xadvance on 100% of glyphs.
struct FontSpec {
    let name: String
    let targetCapPx: Int
    let chars: String
    let extraTracking: Int
    let slantDeg: Double
    let slashWidth: Double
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

func loadFont(url: URL, size: CGFloat, slantDeg: Double) -> CTFont {
    guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
          let desc = descs.first else {
        fatalError("Failed to load font descriptor from \(url.path)")
    }
    if abs(slantDeg) > 0.01 {
        let tanSlant = CGFloat(tan(slantDeg * Double.pi / 180.0))
        var matrix = CGAffineTransform(a: 1.0, b: 0.0, c: tanSlant, d: 1.0, tx: 0.0, ty: 0.0)
        return CTFontCreateWithFontDescriptor(desc, size, &matrix)
    }
    return CTFontCreateWithFontDescriptor(desc, size, nil)
}

func rasterizeHairlineSlash(targetCapPx: Int, slashWidth: Double, canvasW: Int, canvasH: Int, baselineY: Int) -> RenderedGlyph {
    let originX = 28
    let colorSpace = CGColorSpaceCreateDeviceGray()
    var buffer = [UInt8](repeating: 0, count: canvasW * canvasH)
    let slashH = max(9.0, Double(targetCapPx) - ((targetCapPx >= 30) ? 2.0 : 1.0))
    let leanX = max(3.5, slashH * 0.30)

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
        ctx.setStrokeColor(gray: 1.0, alpha: 1.0)
        ctx.setLineWidth(CGFloat(slashWidth))
        ctx.setLineCap(.round)
        let cgBaseY = Double(canvasH - baselineY)
        ctx.move(to: CGPoint(x: Double(originX) + 2.0, y: cgBaseY + 1.0))
        ctx.addLine(to: CGPoint(x: Double(originX) + 2.0 + leanX, y: cgBaseY + slashH))
        ctx.strokePath()
    }

    // Gentle MIP AA threshold preserves silky 1.0-1.4px diagonal hairlines without breaks
    for i in 0..<buffer.count {
        let v = buffer[i]
        if v < 28 {
            buffer[i] = 0
        } else if v > 210 {
            buffer[i] = 255
        } else {
            let norm = Double(v - 28) / Double(210 - 28)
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

    let inkW = maxX - minX + 1
    let inkH = maxY - minY + 1
    if maxX < minX || maxY < minY {
        return RenderedGlyph(char: "/", codePoint: 47, inkX: originX, inkY: baselineY, inkW: 0, inkH: 0, pixels: [], rawAdvance: 4, drawOriginX: originX)
    }
    var cropped = [UInt8](repeating: 0, count: inkW * inkH)
    for y in 0..<inkH {
        let srcRow = (minY + y) * canvasW + minX
        let dstRow = y * inkW
        for x in 0..<inkW {
            cropped[dstRow + x] = buffer[srcRow + x]
        }
    }

    return RenderedGlyph(
        char: "/",
        codePoint: 47,
        inkX: minX,
        inkY: minY,
        inkW: inkW,
        inkH: inkH,
        pixels: cropped,
        rawAdvance: inkW + 2,
        drawOriginX: originX
    )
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
    let originX = 28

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

    // Crisp MIP-friendly S-curve: eliminates gray sunlight halos while keeping slanted bowls silky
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
        return RenderedGlyph(char: ch, codePoint: codePoint, inkX: originX, inkY: baselineY, inkW: 0, inkH: 0, pixels: [], rawAdvance: max(rawAdv, 3), drawOriginX: originX)
    }

    let inkW = maxX - minX + 1
    let inkH = maxY - minY + 1
    if maxX < minX || maxY < minY {
        return RenderedGlyph(char: "/", codePoint: 47, inkX: originX, inkY: baselineY, inkW: 0, inkH: 0, pixels: [], rawAdvance: 4, drawOriginX: originX)
    }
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

func findPointSizeForCapHeight(url: URL, targetCapPx: Int, slantDeg: Double) -> CGFloat {
    var bestSize = CGFloat(targetCapPx) * 1.40
    var bestDiff = Int.max
    let canvasW = max(160, targetCapPx * 4)
    let canvasH = max(160, targetCapPx * 4)
    let baseY = Int(Double(canvasH) * 0.72)

    let low = max(8, Int(Double(targetCapPx) * 1.10))
    let high = Int(Double(targetCapPx) * 1.70)
    for step in low...high {
        let sz = CGFloat(step)
        let f = loadFont(url: url, size: sz, slantDeg: slantDeg)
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
    let ptSize = findPointSizeForCapHeight(url: ttfURL, targetCapPx: spec.targetCapPx, slantDeg: spec.slantDeg)
    let font = loadFont(url: ttfURL, size: ptSize, slantDeg: spec.slantDeg)
    let canvasW = max(180, spec.targetCapPx * 4)
    let canvasH = max(180, spec.targetCapPx * 4)
    let baselineY = Int(Double(canvasH) * 0.72)

    var glyphs: [RenderedGlyph] = []
    for ch in spec.chars {
        if ch == "/" && spec.slashWidth > 0.0 {
            glyphs.append(rasterizeHairlineSlash(targetCapPx: spec.targetCapPx, slashWidth: spec.slashWidth, canvasW: canvasW, canvasH: canvasH, baselineY: baselineY))
        } else {
            glyphs.append(rasterizeChar(ch, font: font, canvasW: canvasW, canvasH: canvasH, baselineY: baselineY))
        }
    }

    let inked = glyphs.filter { $0.inkW > 0 && $0.inkH > 0 }
    let globalMinY = inked.map { $0.inkY }.min() ?? 0
    let globalMaxY = inked.map { $0.inkY + $0.inkH }.max() ?? spec.targetCapPx
    let topPad = 1
    let bottomPad = 1
    let lineH = (globalMaxY - globalMinY) + topPad + bottomPad
    let base = (baselineY - globalMinY) + topPad

    let pad = 2
    let atlasW = glyphs.reduce(pad) { $0 + max($1.inkW, 1) + pad }
    let maxGlyphH = inked.map { $0.inkH }.max() ?? lineH
    let atlasH = maxGlyphH + pad * 2

    var atlas = [UInt8](repeating: 0, count: atlasW * atlasH)
    var fntLines: [String] = []
    fntLines.append("info face=\"BarlowBoldItalic\" size=\(spec.targetCapPx) bold=1 italic=1 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=2,2 outline=0")
    fntLines.append("common lineHeight=\(lineH) base=\(base) scaleW=\(atlasW) scaleH=\(atlasH) pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4")
    fntLines.append("page id=0 file=\"\(spec.name).png\"")
    fntLines.append("chars count=\(glyphs.count)")

    var cursorX = pad
    for g in glyphs {
        if g.inkW == 0 || g.inkH == 0 {
            let spaceAdv = max(3, spec.targetCapPx / 4)
            fntLines.append("char id=\(g.codePoint) x=\(cursorX) y=\(pad) width=0 height=0 xoffset=0 yoffset=0 xadvance=\(spaceAdv) page=0 chnl=15")
            cursorX += 1 + pad
            continue
        }

        let gx = cursorX
        let gy = pad
        for row in 0..<g.inkH {
            let dstOff = (gy + row) * atlasW + gx
            let srcOff = row * g.inkW
            for col in 0..<g.inkW {
                atlas[dstOff + col] = g.pixels[srcOff + col]
            }
        }

        // Garmin CIQ zero-clip invariant: xoffset >= 0 && (xoffset + width) <= xadvance on every glyph
        let xoff: Int
        let xadv: Int
        if g.char == "/" {
            xoff = 1
            xadv = g.inkW + 2
        } else if g.char == "1" {
            let side = max(1, spec.targetCapPx / 24)
            xoff = side
            xadv = g.inkW + side * 2
        } else if g.char == "." || g.char == ":" || g.char == "'" {
            xoff = 1
            xadv = g.inkW + 2
        } else if g.char == "-" || g.char == "+" {
            let side = max(1, spec.targetCapPx / 22)
            xoff = side
            xadv = g.inkW + side * 2
        } else {
            xoff = (spec.targetCapPx >= 40) ? 1 : 0
            xadv = xoff + g.inkW + spec.extraTracking
        }
        precondition(xoff >= 0 && (xoff + g.inkW) <= xadv, "CIQ clip violation on \(spec.name) char \(g.char)")

        let yoff = (g.inkY - globalMinY) + topPad
        fntLines.append("char id=\(g.codePoint) x=\(gx) y=\(gy) width=\(g.inkW) height=\(g.inkH) xoffset=\(xoff) yoffset=\(yoff) xadvance=\(xadv) page=0 chnl=15")
        cursorX += g.inkW + pad
    }

    let pngURL = outDir.appendingPathComponent("\(spec.name).png")
    let fntURL = outDir.appendingPathComponent("\(spec.name).fnt")
    saveGrayscalePNG(pixels: atlas, width: atlasW, height: atlasH, to: pngURL)
    try! (fntLines.joined(separator: "\n") + "\n").write(to: fntURL, atomically: true, encoding: .utf8)

    let adv8 = glyphs.first(where: { $0.char == "8" })?.inkW ?? 0
    print("Generated \(spec.name): pt=\(Int(ptSize)) capTarget=\(spec.targetCapPx) lineH=\(lineH) base=\(base) w8=\(adv8) atlas=\(atlasW)x\(atlasH)")
}

let scriptURL = URL(fileURLWithPath: #filePath).standardizedFileURL
let defaultRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let root: URL = (CommandLine.arguments.count > 1)
    ? URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    : defaultRoot
let ttfURL = root.appendingPathComponent("tools/fonts/Barlow-Bold.ttf")
let outDir = root.appendingPathComponent("resources/fonts")
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [FontSpec] = [
    FontSpec(name: "barlow_68", targetCapPx: 68, chars: "0123456789-", extraTracking: 1, slantDeg: 7.5, slashWidth: 0.0),
    FontSpec(name: "barlow_50", targetCapPx: 50, chars: "0123456789-", extraTracking: 1, slantDeg: 7.5, slashWidth: 0.0),
    FontSpec(name: "barlow_44", targetCapPx: 44, chars: "0123456789.-", extraTracking: 1, slantDeg: 7.5, slashWidth: 0.0),
    FontSpec(name: "barlow_36", targetCapPx: 36, chars: "0123456789-/", extraTracking: 1, slantDeg: 7.5, slashWidth: 1.4),
    FontSpec(name: "barlow_24", targetCapPx: 24, chars: "0123456789.:+-", extraTracking: 1, slantDeg: 7.5, slashWidth: 0.0),
    FontSpec(name: "barlow_zone", targetCapPx: 18, chars: "Z0123456789-:", extraTracking: 1, slantDeg: 7.5, slashWidth: 0.0),
    FontSpec(name: "barlow_sub_17", targetCapPx: 14, chars: "0123456789.:/%+-fhikmptbW' ", extraTracking: 1, slantDeg: 7.5, slashWidth: 1.0),
    FontSpec(name: "barlow_lbl_13", targetCapPx: 11, chars: "0123456789.:/%+-' AGKLNPVWbfhikmpst", extraTracking: 0, slantDeg: 7.5, slashWidth: 1.0),
    FontSpec(name: "barlow_micro_8", targetCapPx: 8, chars: "0123456789AMP", extraTracking: 0, slantDeg: 7.5, slashWidth: 0.0),
]

for spec in specs {
    generateFont(ttfURL: ttfURL, outDir: outDir, spec: spec)
}
