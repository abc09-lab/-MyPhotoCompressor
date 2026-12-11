import SwiftUI

final class HanziStrokeStore {
    static let shared = HanziStrokeStore()
    private var cache: [String: [String]]?

    func strokes(for char: String) -> [String]? {
        if cache == nil {
            if let url = Bundle.main.url(forResource: "hanzi_strokes", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let dict = try? JSONDecoder().decode([String: [String]].self, from: data) {
                cache = dict
            } else {
                cache = [:]
            }
        }
        return cache?[char]
    }
}

struct SVGStrokePath: Shape {
    let svg: String

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tokens = tokenize(svg)
        var i = 0
        var cmd: Character = "M"

        func nextFloat() -> CGFloat {
            guard i < tokens.count else { return 0 }
            let val = Double(tokens[i]) ?? 0
            i += 1
            return CGFloat(val)
        }

        // Make Me a Hanzi 座標系為 1024x1024，Y 軸向上（需翻轉至 UIKit 向下座標系）
        let scale = min(rect.width, rect.height) / 1024.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * scale, y: rect.minY + (900.0 - y) * scale)
        }

        while i < tokens.count {
            let tok = tokens[i]
            if tok.count == 1, let c = tok.first, c.isLetter {
                cmd = c
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                    continue
                }
            }
            switch cmd {
            case "M":
                path.move(to: pt(nextFloat(), nextFloat()))
                cmd = "L"
            case "L":
                path.addLine(to: pt(nextFloat(), nextFloat()))
            case "Q":
                let c1 = pt(nextFloat(), nextFloat())
                let end = pt(nextFloat(), nextFloat())
                path.addQuadCurve(to: end, control: c1)
            case "C":
                let c1 = pt(nextFloat(), nextFloat())
                let c2 = pt(nextFloat(), nextFloat())
                let end = pt(nextFloat(), nextFloat())
                path.addCurve(to: end, control1: c1, control2: c2)
            default:
                i += 1
            }
        }
        return path
    }

    private func tokenize(_ s: String) -> [String] {
        var res: [String] = []
        var cur = ""
        for ch in s {
            if ch.isLetter {
                if !cur.isEmpty { res.append(cur); cur = "" }
                res.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" {
                if !cur.isEmpty { res.append(cur); cur = "" }
            } else if ch == "-" && !cur.isEmpty {
                res.append(cur)
                cur = "-"
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { res.append(cur) }
        return res
    }
}

struct ColoredHanziView: View {
    let char: String
    let codeCount: Int
    let palette: [Color]
    let fallbackGradient: LinearGradient

    var body: some View {
        if let strokes = HanziStrokeStore.shared.strokes(for: char), !strokes.isEmpty {
            let n = max(1, min(5, codeCount))
            ZStack {
                ForEach(0..<strokes.count, id: \.self) { idx in
                    // 按筆順比例將完整筆劃分配落 1..N 碼對應顏色
                    let groupIdx = min(n - 1, Int(Double(idx) / Double(strokes.count) * Double(n)))
                    SVGStrokePath(svg: strokes[idx])
                        .fill(palette[groupIdx % palette.count])
                }
            }
            .frame(width: 112, height: 112)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
        } else {
            // 生僻字找不到向量筆劃時，無縫退回方案 B 漸層分色
            Text(char)
                .font(.system(size: 88, weight: .bold))
                .foregroundStyle(fallbackGradient)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
        }
    }
}
