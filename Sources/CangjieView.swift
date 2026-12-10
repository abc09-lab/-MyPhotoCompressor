import SwiftUI

struct CangjieSheet: View {
    @Environment(\.dismiss) var dismiss
    let isEN: Bool

    @State private var queryText = "適香港人"
    @State private var selectedIdx = 0
    @State private var showCheatSheet = false
    @State private var quizTarget: CangjieEntry = CangjieEngine.randomQuizItem()
    @State private var quizInput = ""
    @State private var quizFeedback = ""
    @State private var score = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. 搜尋列與多字橫向切換膠囊
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                            TextField("輸入中文字即時拆解（如：適香港）", text: $queryText)
                                .onChange(of: queryText) { _ in selectedIdx = 0 }
                            if !queryText.isEmpty {
                                Button { queryText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                            }
                        }
                        .padding(12).background(Color(.secondarySystemGroupedBackground)).cornerRadius(12)

                        let results = CangjieEngine.lookup(text: queryText)
                        if !results.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(results.enumerated()), id: \.offset) { idx, item in
                                        Button { selectedIdx = idx } label: {
                                            Text(item.char).font(.headline).frame(width: 40, height: 40)
                                                .background(selectedIdx == idx ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                                                .foregroundColor(selectedIdx == idx ? .white : .primary).cornerRadius(10)
                                        }
                                    }
                                }
                            }
                            let current = results[min(selectedIdx, results.count - 1)]
                            hkcardsDiagramCard(entry: current)
                        }
                    }

                    // 2. 打字測驗區
                    quizCardSection
                }.padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(isEN ? "Cangjie Guide" : "倉頡．速成拆碼圖解")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showCheatSheet = true } label: { Label("字根貓紙", systemImage: "tablecells").font(.caption.bold()) }
                }
                ToolbarItem(placement: .topBarTrailing) { Button(isEN ? "Done" : "完成") { dismiss() } }
            }
            .sheet(isPresented: $showCheatSheet) { CangjieCheatSheetView() }
        }
    }

    private func hkcardsDiagramCard(entry: CangjieEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Text(entry.char).font(.system(size: 54, weight: .bold))
                    .frame(width: 84, height: 84).background(Color.blue.opacity(0.12)).cornerRadius(16)
                VStack(alignment: .leading, spacing: 6) {
                    Text("倉頡：\(entry.radicals) (\(entry.cjCode))").font(.headline).foregroundColor(.blue)
                    Text("速成：\(entry.steps.first?.radical ?? "")\(entry.steps.count > 1 ? entry.steps.last!.radical : "") (\(entry.suchengCode))")
                        .font(.subheadline.bold()).foregroundColor(.orange)
                    Text(entry.structureType).font(.caption).foregroundColor(.secondary)
                }
            }

            Divider()
            Text("逐步取碼與部位提示（橙框＝速成必取碼）").font(.caption.bold()).foregroundColor(.secondary)

            ForEach(entry.steps) { step in
                HStack(spacing: 12) {
                    Text("\(step.index)").font(.caption.bold()).foregroundColor(.white)
                        .frame(width: 24, height: 24).background(step.isSucheng ? Color.orange : Color.blue).clipShape(Circle())
                    Text("\(step.radical) (\(String(step.key)))").font(.headline).frame(width: 68, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.role).font(.caption.bold()).foregroundColor(step.isSucheng ? .orange : .primary)
                        Text("字形提示：\(step.hint)").font(.caption2).foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(10)
                .background(step.isSucheng ? Color.orange.opacity(0.08) : Color(.tertiarySystemGroupedBackground))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(step.isSucheng ? Color.orange.opacity(0.5) : Color.clear, lineWidth: 1))
                .cornerRadius(10)
            }
        }
        .padding(16).background(Color(.secondarySystemGroupedBackground)).cornerRadius(18)
    }

    private var quizCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("速成 / 倉頡打字練習").font(.headline)
                Spacer()
                Text("得分：\(score)").font(.subheadline.bold()).foregroundColor(.orange)
            }
            HStack {
                Text(quizTarget.char).font(.system(size: 42, weight: .bold)).foregroundColor(.orange)
                TextField("輸入英文字母（如 EU）", text: $quizInput)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.characters).disableAutocorrection(true)
                Button("核對") {
                    let ans = quizInput.trimmingCharacters(in: .whitespaces).uppercased()
                    if ans == quizTarget.suchengCode || ans == quizTarget.cjCode {
                        score += 10; quizFeedback = "✅ 正確！\(quizTarget.char) = \(quizTarget.radicals)"
                        quizTarget = CangjieEngine.randomQuizItem(); quizInput = ""
                    } else { quizFeedback = "❌ 再試下！首碼提示：\(quizTarget.steps.first?.radical ?? "")" }
                }.buttonStyle(.borderedProminent)
            }
            if !quizFeedback.isEmpty { Text(quizFeedback).font(.caption).foregroundColor(.green) }
        }
        .padding(16).background(Color(.secondarySystemGroupedBackground)).cornerRadius(18)
    }
}

struct CangjieCheatSheetView: View {
    @Environment(\.dismiss) var dismiss
    private let keys = Array("ABCDEFGHIJKLMNOPQRSTUVWYZ")
    private let cols = [GridItem(.flexible()), GridItem(.flexible())]
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(keys, id: \.self) { k in
                        HStack(spacing: 10) {
                            Text(String(k)).font(.headline.monospaced()).foregroundColor(.white)
                                .frame(width: 30, height: 30).background(Color.indigo).cornerRadius(8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(CangjieEngine.keyToRadical[k] ?? "").font(.subheadline.bold())
                                Text(CangjieEngine.radicalHints[k] ?? "").font(.caption2).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                        }.padding(10).background(Color(.secondarySystemGroupedBackground)).cornerRadius(12)
                    }
                }.padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("倉頡字母與輔助字形貓紙")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}
