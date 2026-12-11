import SwiftUI

struct CangjieSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) var dismiss
    let isEN: Bool

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    @State private var mode = 0
    @State private var queryText = ""
    @State private var selectedIdx = 0
    @State private var showCheatSheet = false
    @State private var splitHorizontal = false

    private let quizBank = ["香港", "倉頡", "速成", "科技", "蘋果", "電影", "音樂", "快樂", "學習", "宇宙", "時間", "自由", "設計", "玻璃", "夢想", "網絡", "智慧", "世界", "港島", "灣仔", "明月", "春風", "山水", "星辰", "陽光", "海洋", "森林", "城市", "文化", "美食"]
    @State private var isSuchengMode = false
    @State private var quizIndex = 0
    @State private var quizInput = ""
    @State private var correctCount = 0
    @State private var wrongCount = 0
    @State private var revealedHintCount = 0
    @State private var keyboardDisplayMode = 1

    @State private var timerDuration = 0
    @State private var timeRemaining = 0
    @State private var isTimerRunning = false
    @State private var showTimeUpAlert = false
    private let countdownTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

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
                        .foregroundColor(brandAccent)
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
                                    .foregroundColor(brandAccent)
                            }
                        }
                }
            }
            .onReceive(countdownTimer) { _ in
                guard isTimerRunning, timerDuration > 0 else { return }
                if timeRemaining > 0 {
                    timeRemaining -= 1
                } else {
                    isTimerRunning = false
                    showTimeUpAlert = true
                }
            }
            .alert("時間到！", isPresented: $showTimeUpAlert) {
                Button("再挑戰一次") { startTimedChallenge(seconds: timerDuration) }
                Button("返回自由練習", role: .cancel) { timerDuration = 0 }
            } message: {
                Text("你在 \(timerDuration) 秒內共答對 \(correctCount) 題（錯誤 \(wrongCount) 次）！")
            }
        }
    }

    private var lookupView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField(isEN ? "Enter Chinese or English codes..." : "輸入中文字或倉頡字母（如 HDA）", text: $queryText)
                    .autocapitalization(.none).disableAutocorrection(true)
                    .onChange(of: queryText) { _, _ in selectedIdx = 0 }
                if !queryText.isEmpty {
                    Button { queryText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .accessibilityLabel("清除搜尋內容")
                }
            }
            .padding(12).liquidGlassCard(cornerRadius: 14, interactive: true).padding(.horizontal)

            if results.isEmpty {
                Spacer()
                Text(queryText.isEmpty ? "輸入任何中文字查看逐筆分色拆碼\n或點左上角「字根表」隨時翻閱貓紙" : "找不到相符字碼")
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                Spacer()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(results.enumerated()), id: \.offset) { idx, item in
                            Button { selectedIdx = idx } label: {
                                Text(item.char).font(.title2.bold()).frame(width: 44, height: 44)
                                    .background(selectedIdx == idx ? brandAccent : Color.secondary.opacity(0.15))
                                    .foregroundColor(selectedIdx == idx ? .white : .primary).cornerRadius(10)
                            }
                        }
                    }.padding(.horizontal)
                }

                if results.indices.contains(selectedIdx) {
                    let entry = results[selectedIdx]
                    let codes = Array(entry.code.uppercased())
                    let palette: [Color] = [
                        Color(red: 1.0, green: 0.82, blue: 0.05),
                        Color(red: 1.0, green: 0.45, blue: 0.15),
                        Color(red: 0.15, green: 0.72, blue: 1.0),
                        Color(red: 0.20, green: 0.84, blue: 0.45),
                        Color(red: 0.78, green: 0.35, blue: 1.0)
                    ]
                    let hasVector = HanziStrokeStore.shared.strokes(for: entry.char) != nil
                    VStack(spacing: 12) {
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

                        Text(hasVector ? "逐筆向量智能分色（對應下方 1–\(codes.count) 碼）" : (splitHorizontal ? "左右分色（點擊切換）" : "上下分色（點擊切換）"))
                            .font(.caption2).foregroundColor(.secondary)

                        HStack(spacing: 8) {
                            ForEach(0..<codes.count, id: \.self) { idx in
                                let ch = codes[idx]
                                let root = CangjieDictionary.keyToRoot(ch)
                                let col = palette[idx % palette.count]
                                let subRoots = CangjieEngine.radicalHints[ch] ?? root
                                VStack(spacing: 3) {
                                    Text("\(idx + 1)").font(.caption2.bold()).foregroundColor(.black.opacity(0.75))
                                    Text(root).font(.title2.bold()).foregroundColor(.black)
                                    Text(String(ch)).font(.caption2.bold().monospaced()).foregroundColor(.black.opacity(0.8))
                                    Text(subRoots)
                                        .font(.caption2.weight(.medium))
                                        .foregroundColor(.black.opacity(0.85))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.65)
                                        .padding(.horizontal, 3)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 82)
                                .background(col)
                                .cornerRadius(12)
                                .shadow(color: col.opacity(0.35), radius: 4, y: 2)
                            }
                        }

                        Text("速成碼：\(CangjieDictionary.quickCode(for: entry.code))")
                            .font(.subheadline.bold()).foregroundColor(brandAccent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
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
        let fullCode = answerEntry?.code.uppercased() ?? ""
        let expectedCode: String = {
            if isSuchengMode, fullCode.count > 2, let f = fullCode.first, let l = fullCode.last {
                return "\(f)\(l)"
            }
            return fullCode
        }()
        let maxSlots = isSuchengMode ? 2 : 5
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Picker("", selection: $isSuchengMode) {
                    Text("倉頡").tag(false)
                    Text("速成").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 116)
                .onChange(of: isSuchengMode) { _, _ in
                    quizInput = ""
                    revealedHintCount = 0
                }

                scoreBox(title: "答對", value: "\(correctCount)", color: signalSuccess)
                scoreBox(title: "錯誤", value: "\(wrongCount)", color: signalDestructive)

                Menu {
                    Button("自由練習（不限時）") { timerDuration = 0; isTimerRunning = false }
                    Button("1 分鐘極速挑戰") { startTimedChallenge(seconds: 60) }
                    Button("2 分鐘耐力挑戰") { startTimedChallenge(seconds: 120) }
                } label: {
                    VStack(spacing: 2) {
                        Text(timerDuration > 0 ? "剩餘" : "計時").font(.caption2).foregroundColor(.secondary)
                        Text(timerDuration > 0 ? "\(timeRemaining)s" : "開啟")
                            .font(.headline.monospacedDigit())
                            .foregroundColor(timerDuration > 0 && timeRemaining <= 10 ? signalDestructive : brandAccent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .liquidGlassCard(cornerRadius: 12, interactive: true)
                }
            }
            .padding(.horizontal)

            VStack(spacing: 8) {
                Text(targetChar)
                    .font(.system(size: 72, weight: .bold))

                HStack(spacing: 6) {
                    ForEach(0..<maxSlots, id: \.self) { i in
                        let chars = Array(quizInput.uppercased())
                        let expChars = Array(expectedCode)
                        let hasTyped = i < chars.count
                        let isHinted = !hasTyped && i < revealedHintCount && i < expChars.count
                        let txt: String = {
                            if hasTyped { return CangjieDictionary.keyToRoot(chars[i]) }
                            if isHinted { return CangjieDictionary.keyToRoot(expChars[i]) }
                            return "\(i + 1)"
                        }()
                        Text(txt)
                            .font(.subheadline.bold())
                            .frame(width: 36, height: 36)
                            .background(hasTyped ? brandAccent : (isHinted ? brandAccent.opacity(0.35) : Color.secondary.opacity(0.18)))
                            .foregroundColor(hasTyped || isHinted ? .white : .secondary)
                            .cornerRadius(8)
                    }
                }


                if revealedHintCount > 0 {
                    let expChars = Array(expectedCode)
                    let shown = expChars.prefix(revealedHintCount).map { "\(CangjieDictionary.keyToRoot($0))(\($0))" }.joined(separator: " → ")
                    Text("逐碼提示 (\(min(revealedHintCount, expChars.count))/\(expChars.count))：\(shown)")
                        .font(.caption.bold())
                        .foregroundColor(brandAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .liquidGlassCard(cornerRadius: 20, interactive: false)
            .padding(.horizontal)
            Spacer(minLength: 0)

            appleNativeStyleKeyboard(expectedCode: expectedCode, maxSlots: maxSlots)
        }
    }

    private func startTimedChallenge(seconds: Int) {
        timerDuration = seconds
        timeRemaining = seconds
        correctCount = 0
        wrongCount = 0
        quizInput = ""
        revealedHintCount = 0
        isTimerRunning = true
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

    private func appleNativeStyleKeyboard(expectedCode: String, maxSlots: Int) -> some View {
        let row1: [Character] = ["Q","W","E","R","T","Y","U","I","O","P"]
        let row2: [Character] = ["A","S","D","F","G","H","J","K","L"]
        let row3: [Character] = ["Z","X","C","V","B","N","M"]

        return VStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(row1, id: \.self) { key in
                    nativeKeyButton(key: key, maxSlots: maxSlots)
                }
            }

            HStack(spacing: 5) {
                ForEach(row2, id: \.self) { key in
                    nativeKeyButton(key: key, maxSlots: maxSlots)
                }
            }
            .padding(.horizontal, 14)

            HStack(spacing: 5) {
                Button {
                    keyboardDisplayMode = (keyboardDisplayMode + 1) % 3
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text(keyboardDisplayMode == 0 ? "倉" : (keyboardDisplayMode == 1 ? "倉/A" : "ABC"))
                        .font(.caption.bold())
                        .frame(minWidth: 40, maxWidth: 56)
                        .frame(height: 44)
                        .background(Color(.systemGray4))
                        .foregroundColor(.primary)
                        .cornerRadius(6)
                }
                .accessibilityLabel("切換鍵盤顯示模式")

                ForEach(row3, id: \.self) { key in
                    nativeKeyButton(key: key, maxSlots: maxSlots)
                }

                Button {
                    if !quizInput.isEmpty { quizInput.removeLast() }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: "delete.left")
                        .font(.callout.weight(.medium))
                        .frame(minWidth: 40, maxWidth: 56)
                        .frame(height: 44)
                        .background(Color(.systemGray4))
                        .foregroundColor(.primary)
                        .cornerRadius(6)
                }
                .accessibilityLabel("刪除一個字碼")
            }

            HStack(spacing: 6) {
                Button {
                    let expLen = max(1, expectedCode.count)
                    if revealedHintCount < expLen { revealedHintCount += 1 }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text("提示")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 50, maxWidth: 72)
                        .frame(height: 44)
                        .background(Color(.systemGray4))
                        .foregroundColor(.primary)
                        .cornerRadius(6)
                }

                Button { showCheatSheet = true } label: {
                    Image(systemName: "tablecells")
                        .font(.callout.weight(.medium))
                        .frame(minWidth: 44, maxWidth: 60)
                        .frame(height: 44)
                        .background(Color(.systemGray4))
                        .foregroundColor(.primary)
                        .cornerRadius(6)
                }
                .accessibilityLabel("開啟字根貓紙")

                Button { checkQuizAnswer(expected: expectedCode) } label: {
                    Text(isSuchengMode ? "速成出字" : "倉頡出字")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color(.secondarySystemGroupedBackground))
                        .foregroundColor(.primary)
                        .cornerRadius(6)
                        .shadow(color: .black.opacity(0.25), radius: 0.5, y: 1)
                }

                Button {
                    quizIndex += 1
                    quizInput = ""
                    revealedHintCount = 0
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text("Pass")
                        .font(.subheadline.bold())
                        .frame(minWidth: 62, maxWidth: 84)
                        .frame(height: 44)
                        .background(brandAccent)
                        .foregroundColor(.white)
                        .cornerRadius(6)
                }
                .accessibilityLabel("跳過此題")
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.28))
    }

    @ViewBuilder
    private func nativeKeyButton(key: Character, maxSlots: Int) -> some View {
        let root = CangjieDictionary.keyToRoot(key)
        Button {
            if quizInput.count < maxSlots {
                quizInput.append(key)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } label: {
            Group {
                if keyboardDisplayMode == 0 {
                    Text(root).font(.headline.weight(.medium))
                } else if keyboardDisplayMode == 1 {
                    VStack(spacing: 0) {
                        Text(String(key))
                            .font(.caption2.bold().monospaced())
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 3)
                        Text(root)
                            .font(.callout.weight(.semibold))
                    }
                } else {
                    Text(String(key)).font(.headline.weight(.medium))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color(.secondarySystemGroupedBackground))
            .foregroundColor(.primary)
            .cornerRadius(6)
            .shadow(color: .black.opacity(0.28), radius: 0.5, y: 1)
        }
        .accessibilityLabel("\(root)，字母 \(key)")
    }

    private func checkQuizAnswer(expected: String) {
        let user = quizInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !user.isEmpty else { return }
        if user == expected {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            correctCount += 1
            quizIndex += 1
            quizInput = ""
            revealedHintCount = 0
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            wrongCount += 1
            let expLen = max(1, expected.count)
            if revealedHintCount < expLen { revealedHintCount += 1 }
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
    @State private var chartMode = 0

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
            RootItem(key: "N", main: "弓", aux: "𠃍 亅 乙 乚 夕", examples: "疋 丑 小 久 乞 虱")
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
            RootItem(key: "X", main: "難", aux: "用於特殊繁瑣字形", examples: "齊 臼 爿 虍 聿"),
            RootItem(key: "Z", main: "重", aux: "用於輸入標點符號", examples: "標點符號專用")
        ])
    ]
    private let quickComboList: [(char: String, first: String, last: String, code: String)] = [
        ("的", "竹(H)", "戈(I)", "竹戈 (HI)"),
        ("是", "日(A)", "人(O)", "日人 (AO)"),
        ("在", "大(K)", "土(G)", "大土 (KG)"),
        ("有", "大(K)", "月(B)", "大月 (KB)"),
        ("個", "人(O)", "口(R)", "人口 (OR)"),
        ("這", "卜(Y)", "火(F)", "卜火 (YF)"),
        ("為", "戈(I)", "火(F)", "戈火 (IF)"),
        ("會", "人(O)", "日(A)", "人日 (OA)"),
        ("時", "日(A)", "戈(I)", "日戈 (AI)"),
        ("可", "一(M)", "口(R)", "一口 (MR)"),
        ("地", "土(G)", "木(D)", "土木 (GD)"),
        ("就", "卜(Y)", "山(U)", "卜山 (YU)"),
        ("也", "心(P)", "木(D)", "心木 (PD)"),
        ("得", "竹(H)", "戈(I)", "竹戈 (HI)"),
        ("說", "卜(Y)", "山(U)", "卜山 (YU)"),
        ("看", "竹(H)", "山(U)", "竹山 (HU)"),
        ("想", "木(D)", "心(P)", "木心 (DP)"),
        ("好", "女(V)", "木(D)", "女木 (VD)"),
        ("謝", "卜(Y)", "戈(I)", "卜戈 (YI)"),
        ("港", "水(E)", "山(U)", "水山 (EU)")
    ]

    var body: some View {
        VStack(spacing: 10) {
            Picker("", selection: $chartMode) {
                Text("24字根總表").tag(0)
                Text("速成常用速查").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            ScrollView {
                if chartMode == 0 {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(categories) { cat in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(cat.name).font(.subheadline.bold()).foregroundColor(cat.color).padding(.horizontal, 4)
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                    ForEach(cat.items) { item in
                                        HStack(spacing: 8) {
                                            VStack(spacing: 1) {
                                                Text(item.main).font(.title3.bold())
                                                Text(item.key).font(.caption2.bold().monospaced()).foregroundColor(cat.color)
                                            }
                                            .frame(width: 34)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.aux).font(.caption.bold()).lineLimit(1)
                                                Text("例：\(item.examples)").font(.caption2).foregroundColor(.secondary).lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .padding(8)
                                        .liquidGlassCard(cornerRadius: 12, interactive: false)
                                    }
                                }
                            }
                        }
                    }.padding(.horizontal)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(quickComboList, id: \.char) { item in
                            HStack {
                                Text(item.char).font(.title2.bold())
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(item.code).font(.caption.bold()).foregroundColor(.primary)
                                    Text("\(item.first) + \(item.last)").font(.caption2).foregroundColor(.secondary)
                                }
                            }
                            .padding(10)
                            .liquidGlassCard(cornerRadius: 12, interactive: false)
                        }
                    }.padding(.horizontal)
                }
            }
        }
    }
}
