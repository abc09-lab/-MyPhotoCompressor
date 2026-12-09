import SwiftUI

struct CangjieSheet: View {
    @Environment(\.dismiss) var dismiss
    let isEN: Bool

    @State private var queryText = "香港人"
    @State private var quizTarget: CangjieEntry = CangjieEngine.randomQuizItem()
    @State private var quizInput = ""
    @State private var quizFeedback = ""
    @State private var score = 0

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(isEN ? "1. Cangjie & Sucheng Lookup" : "1. 倉頡 / 速成拆碼字典（輸入中文字即時拆解）")) {
                    TextField(isEN ? "Enter Chinese characters" : "輸入要查詢嘅中文字（例如：鬱響龍）", text: $queryText)
                    let results = CangjieEngine.lookup(text: queryText)
                    ForEach(results) { item in
                        HStack {
                            Text(item.char).font(.title2).bold().frame(width: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("倉頡：\(item.cjCode)  •  速成：\(item.suchengCode)").font(.subheadline).bold().foregroundColor(.blue)
                                Text("字根：\(item.radicals)").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section(header: Text(isEN ? "2. Typing Quiz (Score: \(score))" : "2. 速成 / 倉頡打字練習（得分：\(score)）")) {
                    HStack {
                        Text(isEN ? "Target:" : "題目字：")
                        Text(quizTarget.char).font(.largeTitle).bold().foregroundColor(.orange)
                        Spacer()
                        Button(isEN ? "Skip / Hint" : "提示 / 換題") {
                            quizFeedback = "答案：速成 [\(quizTarget.suchengCode)] / 倉頡 [\(quizTarget.cjCode)]（\(quizTarget.radicals)）"
                            quizTarget = CangjieEngine.randomQuizItem()
                            quizInput = ""
                        }.font(.caption)
                    }

                    TextField(isEN ? "Type English keys (e.g. EU)" : "輸入英文字母碼（速成或倉頡皆可）", text: $quizInput)
                        .textInputAutocapitalization(.characters)
                        .disableAutocorrection(true)

                    Button(isEN ? "Check Answer" : "提交核對") {
                        let ans = quizInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        if ans == quizTarget.suchengCode || ans == quizTarget.cjCode {
                            score += 10
                            quizFeedback = "✅ 正確！\(quizTarget.char) = \(quizTarget.radicals)"
                            quizTarget = CangjieEngine.randomQuizItem()
                            quizInput = ""
                        } else {
                            quizFeedback = "❌ 未啱，再試下！（提示首碼：\(quizTarget.radicals.prefix(1))）"
                        }
                    }.bold()

                    if !quizFeedback.isEmpty { Text(quizFeedback).font(.footnote).foregroundColor(.green) }
                }
            }
            .navigationTitle(isEN ? "Cangjie / Sucheng" : "倉頡・速成字典練習")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(isEN ? "Done" : "完成") { dismiss() } } }
        }
    }
}
