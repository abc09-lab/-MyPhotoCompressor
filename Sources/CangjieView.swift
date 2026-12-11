import SwiftUI

struct CangjieSheet: View {
    @Environment(\.dismiss) var dismiss
    let isEN: Bool

    @State private var mode = 0
    @State private var queryText = ""
    @State private var selectedIdx = 0
    @State private var showCheatSheet = false

    private let quizBank = ["香港", "倉頡", "速成", "科技", "蘋果", "電影", "音樂", "快樂", "學習", "宇宙", "時間", "自由", "設計", "玻璃", "夢想", "網絡", "智慧", "世界", "港島", "灣仔"]
    @State private var quizIndex = 0
    @State private var quizInput = ""
    @State private var correctCount = 0
    @State private var wrongCount = 0
    @State private var useCustomKeyboard = true
    @State private var showHint = false
    @State private var splitHorizontal = false // false: 由上至下分色, true: 由左至右分色

    private var results: [CangjieEntry] {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return CangjieDictionary.lookup(query: q)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("", selection: $mode) {
                    Text(isEN ? "Lookup" : "拆碼字典").tag(0)
                    Text(isEN ? "Quiz" : "打字測驗").tag(1)
                    Text(isEN ? "Chart" : "字根貓紙").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if mode == 0 {
                    lookupView
                } else if mode == 1 {
                    quizView
                } else {
                    CangjieRootChartView()
                }
            }
            .padding(.top, 6)
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Cangjie 5 Dictionary" : "倉頡五代字典與練習")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showCheatSheet = true } label: {
                        Label(isEN ? "Chart" : "字根表", systemImage: "tablecells").font(.caption.bold())
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
            .sheet(isPresented: $showCheatSheet) {
                NavigationStack {
                    CangjieRootChartView()
                        .navigationTitle("倉頡字根分類貓紙")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("關閉") { showCheatSheet = false }
                            }
                        }
                }
            }
        }
    }

    private var lookupView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField(isEN ? "Enter Chinese or English codes..." : "輸入中文字或倉頡字母（如 HDA）", text: $queryText)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .onChange(of: queryText) { _, _ in selectedIdx = 0 }
                if !queryText.isEmpty {
                    Button { queryText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                }
            }
            .padding(12)
            .liquidGlassCard(cornerRadius: 14, interactive: true)
            .padding(.horizontal)

            if results.isEmpty {
                Spacer()
                Text(queryText.isEmpty ? "輸入任何中文字查看完整拆碼步驟\n或點左上角「字根表」隨時翻閱貓紙" : "找不到相符字碼")
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                Spacer()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(results.enumerated()), id: \.offset) { idx, item in
                            Button { selectedIdx = idx } label: {
                                Text(item.char)
                                    .font(.title2.bold())
                                    .frame(width: 44, height: 44)
                                    .background(selectedIdx == idx ? Color.accentColor : Color.secondary.opacity(0.15))
                                    .foregroundColor(selectedIdx == idx ? .white : .primary)
                                    .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                                if results.indices.contains(selectedIdx) {
                    let entry = results[selectedIdx]
                    let codes = Array(entry.code.uppercased())
                    let palette: [Color] = [
                        Color(white: 0.28), // 1: 深灰
                        .orange,            // 2: 橙
                        .blue,              // 3: 藍
                        .green,             // 4: 綠
                        .purple             // 5: 紫
                    ]

                    VStack(spacing: 14) {
                        // 大字分色預覽（點擊切換上下 / 左右分色方向）
                        let hasVector = HanziStrokeStore.shared.strokes(for: entry.char) != nil
                        ColoredHanziView(
                            char: entry.char,
                            codeCount: codes.count,
                            palette: palette,
                            fallbackGradient: sharpCodeGradient(count: codes.count, palette: palette, horizontal: splitHorizontal)
                        )
                        .onTapGesture {
                            guard !hasVector else { return }
                            withAnimation(.spring(response: 0.3)) { splitHorizontal.toggle() }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }

                        Text(hasVector ? "✨ 逐筆向量智能分色（對應下方 1–\(codes.count) 碼）" : (splitHorizontal ? "↔ 左右分色模式（點擊大字切換）" : "↕ 上下分色模式（點擊大字切換）"))
                            .font(.caption2)
                            .foregroundColor(.secondary)

                        // 下方 1-5 碼對應色塊（同你截圖底部色標一致）
                        HStack(spacing: 8) {
                            ForEach(0..<codes.count, id: \.self) { idx in
                                let ch = codes[idx]
                                let root = CangjieDictionary.keyToRoot(ch)
                                let col = palette[idx % palette.count]
                                VStack(spacing: 3) {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white.opacity(0.85))
                                    Text(root)
                                        .font(.title2.bold())
                                        .foregroundColor(.white)
                                    Text(String(ch))
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.white.opacity(0.9))
                                }
                                .frame(width: 50, height: 68)
                                .background(col)
                                .cornerRadius(12)
                                .shadow(color: col.opacity(0.35), radius: 4, y: 2)
                            }
                        }

                        Text("速成碼：\(CangjieDictionary.quickCode(for: entry.code))")
                            .font(.subheadline.bold())
                            .foregroundColor(.orange)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 20, interactive: false)
                    .padding(.horizontal)
                }
                Spacer()
            }
        }
    }

    private var quizView: some View {
        let targetWord = quizBank[quizIndex % quizBank.count]
        let targetChar = String(targetWord.first ?? "香")
        let answerEntry = CangjieDictionary.lookup(query: targetChar).first
        let expectedCode = answerEntry?.code.uppercased() ?? ""

        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                scoreBox(title: "正確", value: "\(correctCount)", color: .green)
                scoreBox(title: "錯誤", value: "\(wrongCount)", color: .red)
                scoreBox(title: "題目", value: "\(quizIndex + 1)", color: .blue)
            }
            .padding(.horizontal)

            VStack(spacing: 8) {
                Text(targetChar).font(.system(size: 76, weight: .bold))
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        let chars = Array(quizInput.uppercased())
                        let txt = i < chars.count ? CangjieDictionary.keyToRoot(chars[i]) : "\(i + 1)"
                        Text(txt)
                            .font(.subheadline.bold())
                            .frame(width: 34, height: 34)
                            .background(i < chars.count ? Color.orange : Color.secondary.opacity(0.18))
                            .foregroundColor(i < chars.count ? .white : .secondary)
                            .cornerRadius(8)
                    }
                }
                if showHint, let ans = answerEntry {
                    Text("提示：\(ans.code.uppercased().map { CangjieDictionary.keyToRoot($0) }.joined(separator: " ")) (\(ans.code.uppercased()))")
                        .font(.caption.bold()).foregroundColor(.orange)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .liquidGlassCard(cornerRadius: 20, interactive: false)
            .padding(.horizontal)

            HStack {
                Toggle(isOn: $useCustomKeyboard) {
                    Text(useCustomKeyboard ? "⌨️ 內置倉頡字根鍵盤" : "🔤 系統英文鍵盤輸入").font(.caption.bold())
                }
            }
            .padding(.horizontal, 18)

            if useCustomKeyboard {
                customCangjieKeyboard(expectedCode: expectedCode)
            } else {
                VStack(spacing: 10) {
                    TextField("用系統英文鍵盤輸入字碼（例如 HDA）", text: $quizInput)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .padding(.horizontal)
                        .onSubmit { checkQuizAnswer(expected: expectedCode) }

                    HStack(spacing: 12) {
                        Button("提示") { showHint = true }.buttonStyle(.bordered)
                        Button("字根表") { showCheatSheet = true }.buttonStyle(.bordered)
                        Button("出字確認") { checkQuizAnswer(expected: expectedCode) }.buttonStyle(.borderedProminent)
                    }
                }
                Spacer()
            }
        }
    }
    private func scoreBox(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundColor(.secondary)
            Text(value).font(.headline.monospacedDigit()).foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .liquidGlassCard(cornerRadius: 12, interactive: false)
    }

    private func customCangjieKeyboard(expectedCode: String) -> some View {
        let rows: [[Character]] = [
            ["Q","W","E","R","T","Y","U","I","O","P"],
            ["A","S","D","F","G","H","J","K","L"],
            ["X","Z","C","V","B","N","M"]
        ]
        return VStack(spacing: 6) {
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(rows[r], id: \.self) { key in
                        Button {
                            if quizInput.count < 5 {
                                quizInput.append(key)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        } label: {
                            Text(CangjieDictionary.keyToRoot(key))
                                .font(.system(size: 16, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(Color(.secondarySystemGroupedBackground))
                                .foregroundColor(.primary)
                                .cornerRadius(8)
                                .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                        }
                    }
                    if r == 2 {
                        Button {
                            if !quizInput.isEmpty { quizInput.removeLast() }
                        } label: {
                            Image(systemName: "delete.left.fill")
                                .frame(width: 44, height: 40)
                                .background(Color.red.opacity(0.18))
                                .foregroundColor(.red)
                                .cornerRadius(8)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Button("提示") { showHint = true }
                    .font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.secondary.opacity(0.2)).cornerRadius(10)
                Button("字根表") { showCheatSheet = true }
                    .font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.blue.opacity(0.2)).foregroundColor(.blue).cornerRadius(10)
                Button("出字") { checkQuizAnswer(expected: expectedCode) }
                    .font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.accentColor).foregroundColor(.white).cornerRadius(10)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
    }

    private func checkQuizAnswer(expected: String) {
        let user = quizInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !user.isEmpty else { return }
        if user == expected {
            correctCount += 1
            quizIndex += 1
            quizInput = ""
            showHint = false
        } else {
            wrongCount += 1
            showHint = true
        }
    }

    private func sharpCodeGradient(count: Int, palette: [Color], horizontal: Bool) -> LinearGradient {
        let n = max(1, min(5, count))
        var stops: [Gradient.Stop] = []
        for i in 0..<n {
            let col = palette[i % palette.count]
            let start = Double(i) / Double(n)
            let end = Double(i + 1) / Double(n)
            stops.append(.init(color: col, location: start + 0.001))
            stops.append(.init(color: col, location: end - 0.001))
        }
        return LinearGradient(
            stops: stops,
            startPoint: horizontal ? .leading : .top,
            endPoint: horizontal ? .trailing : .bottom
        )
    }
}

struct CangjieRootChartView: View {
    struct RootItem: Identifiable {
        let id = UUID()
        let key: String
        let main: String
        let aux: String
        let examples: String
    }

    struct RootCategory: Identifiable {
        let id = UUID()
        let name: String
        let color: Color
        let items: [RootItem]
    }

    private let categories: [RootCategory] = [
        RootCategory(name: "哲理類", color: .purple, items: [
            RootItem(key: "A", main: "日", aux: "曰 罒", examples: "巴 旦"),
            RootItem(key: "B", main: "月", aux: "冂 冖 夕 爫", examples: "同 軍 然 妥"),
            RootItem(key: "C", main: "金", aux: "丷 八 儿", examples: "兌 貝 匹"),
            RootItem(key: "D", main: "木", aux: "寸 才 朩", examples: "寸 五"),
            RootItem(key: "E", main: "水", aux: "氵 氺 又", examples: "河 泰 叉"),
            RootItem(key: "F", main: "火", aux: "灬 小 ⺌", examples: "紅 黑 光 尖"),
            RootItem(key: "G", main: "土", aux: "士", examples: "坡 吉")
        ]),
        RootCategory(name: "筆劃類", color: .orange, items: [
            RootItem(key: "H", main: "竹", aux: "⺮ 斤 丿", examples: "笑 斤 刀"),
            RootItem(key: "I", main: "戈", aux: "丶 厶 广", examples: "之 台 床"),
            RootItem(key: "J", main: "十", aux: "宀", examples: "安"),
            RootItem(key: "K", main: "大", aux: "ナ 犭 乂 疒", examples: "父 右 病"),
            RootItem(key: "L", main: "中", aux: "丨 肀 衤", examples: "川 書 衫"),
            RootItem(key: "M", main: "一", aux: "工 厂 丆", examples: "功 底 刁 石"),
            RootItem(key: "N", main: "弓", aux: "𠃍 亅 乙 乚 夕", examples: "疋 丑 小 久 乞")
        ]),
        RootCategory(name: "人體類", color: .green, items: [
            RootItem(key: "O", main: "人", aux: "亻 入 八", examples: "仁 午 合 尺 家"),
            RootItem(key: "P", main: "心", aux: "忄 㣺 勹 匕 七", examples: "怡 恭 勾 象 化 代"),
            RootItem(key: "Q", main: "手", aux: "扌 丰 夫 牛", examples: "打 牛 夫 年"),
            RootItem(key: "R", main: "口", aux: "口", examples: "品 呂")
        ]),
        RootCategory(name: "字形類", color: .cyan, items: [
            RootItem(key: "S", main: "尸", aux: "匚 コ 丁 巨", examples: "匡 己 司 長 豕"),
            RootItem(key: "T", main: "廿", aux: "艹 廾 业 並", examples: "草 升 共 並 羊 虛"),
            RootItem(key: "U", main: "山", aux: "凵 乚 屮", examples: "凶 孔 逆"),
            RootItem(key: "V", main: "女", aux: "ㄑ 𠄌 乚 幺", examples: "巡 斷 以 衣"),
            RootItem(key: "W", main: "田", aux: "囗 毋", examples: "困 母"),
            RootItem(key: "Y", main: "卜", aux: "⺊ 亠 辶 冫", examples: "正 言 斗 迫")
        ]),
        RootCategory(name: "難字重碼", color: .gray, items: [
            RootItem(key: "X", main: "難", aux: "齊 臼 爿 虍 聿", examples: "特殊繁鎖字形"),
            RootItem(key: "Z", main: "重", aux: "標點符號專用", examples: "輸入標點符號")
        ])
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(categories) { cat in
                    HStack(spacing: 0) {
                        Text(cat.name.map { String($0) }.joined(separator: "\n"))
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .frame(width: 28)
                            .frame(maxHeight: .infinity)
                            .padding(.vertical, 8)
                            .background(cat.color)

                        VStack(spacing: 4) {
                            ForEach(cat.items) { item in
                                HStack(spacing: 8) {
                                    HStack(spacing: 4) {
                                        Text(item.main).font(.headline)
                                        Text(item.key).font(.caption.bold().monospaced()).foregroundColor(cat.color)
                                    }
                                    .frame(width: 46, alignment: .leading)

                                    Text(item.aux)
                                        .font(.subheadline)
                                        .padding(.horizontal, 8).padding(.vertical, 4)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(cat.color.opacity(0.14))
                                        .cornerRadius(6)

                                    Text(item.examples)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .frame(width: 64, alignment: .trailing)
                                }
                            }
                        }
                        .padding(8)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .liquidGlassCard(cornerRadius: 14, interactive: false)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 16)
        }
        .liquidAmbientBackground()
    }
}
