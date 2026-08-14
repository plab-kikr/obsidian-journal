import SwiftUI
import JournalCore

/// 팝오버가 열릴 때마다 "오늘"을 다시 읽는다.
/// 뷰가 앱 실행 시 한 번만 만들어지므로, 이게 없으면 날짜·질문·히트맵이 실행일에 굳는다.
final class TodayClock: ObservableObject {
    @Published private(set) var today = Date()

    func refresh() { today = Date() }
}

struct JournalView: View {
    @ObservedObject var clock: TodayClock
    var onSaved: () -> Void = {}
    var streakProvider: () -> (Int, Set<Date>) = { (0, []) }

    @State private var text = ""
    @State private var mood = "🙂"
    @State private var energy = 3
    @State private var savedFlash = false
    @State private var showVaultError = false
    @State private var streakCount = 0
    @State private var journaledDates: Set<Date> = []
    @FocusState private var editorFocused: Bool

    private let moods = ["😄", "🙂", "😐", "😔", "😫"]
    private let prompts = [
        "오늘 가장 고민됐던 결정 하나는?",
        "오늘 막힌 지점과, 그때 택한 우회는?",
        "다시 한다면 다르게 할 일 하나는?",
        "오늘 새로 알게 된·놀란 것은?",
        "지금 가장 신경 쓰이는(불안한) 일은?",
        "이번 주 방향이 맞다고 느끼나? 아니면 왜?",
        "오늘 누구와의 대화가 기억에 남나?",
        "오늘의 나에게 잘했다고 말해줄 한 가지는?",
    ]

    private var todayPrompt: String {
        let doy = Calendar.current.ordinality(of: .day, in: .year, for: clock.today) ?? 0
        return prompts[doy % prompts.count]
    }

    private var dateLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 (E)"
        return f.string(from: clock.today)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 헤더: 날짜 + 기분 + 에너지
            HStack {
                Text(dateLabel).font(.headline)
                if streakCount >= 1 {
                    Text("🔥\(streakCount)일")
                        .font(.subheadline).foregroundStyle(.orange)
                }
                Spacer()
                HStack(spacing: 2) {
                    ForEach(moods, id: \.self) { m in
                        Text(m)
                            .font(.system(size: 16))
                            .opacity(mood == m ? 1 : 0.35)
                            .scaleEffect(mood == m ? 1.15 : 1)
                            .onTapGesture { mood = m }
                    }
                }
            }

            HStack(spacing: 6) {
                Text("에너지").font(.caption).foregroundStyle(.secondary)
                ForEach(1...5, id: \.self) { i in
                    Circle()
                        .fill(i <= energy ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(width: 11, height: 11)
                        .onTapGesture { energy = i }
                }
            }

            // 오늘의 질문 (무시 가능한 보조 프롬프트)
            Text("💭 \(todayPrompt)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // 자유 일기 입력
            TextEditor(text: $text)
                .font(.body)
                .focused($editorFocused)
                .frame(minHeight: 180, maxHeight: .infinity)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("오늘 하루, 생각, 감정을 자유롭게…")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8).padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))

            VStack(alignment: .leading, spacing: 3) {
                Text("최근 8주").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    ForEach(Array(recentWeeks(8).enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 3) {
                            ForEach(week, id: \.self) { day in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(cellColor(day))
                                    .frame(width: 11, height: 11)
                                    .overlay(
                                        isToday(day)
                                        ? RoundedRectangle(cornerRadius: 2).stroke(Color.primary, lineWidth: 1)
                                        : nil
                                    )
                            }
                        }
                    }
                }
            }

            // 하단: 저장
            HStack {
                Text("⌥⌘J 로 빠르게 열기")
                    .font(.caption2).foregroundStyle(.tertiary)
                if savedFlash {
                    Label("저장됨", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green).transition(.opacity)
                }
                Spacer()
                Button(action: save) { Text("저장  ⌘↵") }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 380)
        .onAppear {
            editorFocused = true
            refreshStreakSnapshot()
        }
        .onChange(of: clock.today) { _ in
            // 팝오버 재표시 시 clock 이 갱신되는데, NSHostingController 가 재사용되어
            // onAppear 는 다시 안 불릴 수 있다. clock.today 변화에 맞춰 히트맵도 같이 갱신.
            refreshStreakSnapshot()
        }
        .alert("vault를 찾을 수 없어요", isPresented: $showVaultError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("~/.config/obsidian-journal/vault 파일에 Obsidian vault 절대경로를 한 줄로 적어주세요.")
        }
    }

    private func save() {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        guard JournalStore.append(text: body, mood: mood, energy: energy) != nil else {
            showVaultError = true
            return
        }
        text = ""
        withAnimation { savedFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation { savedFlash = false }
            onSaved()
        }
    }

    private func recentWeeks(_ n: Int) -> [[Date]] {
        var cal = Calendar.current
        cal.firstWeekday = 2  // 월요일 시작
        let todayStart = cal.startOfDay(for: clock.today)
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: todayStart)
        let thisMonday = cal.date(from: comps)!
        var weeks: [[Date]] = []
        for w in stride(from: n - 1, through: 0, by: -1) {
            let monday = cal.date(byAdding: .day, value: -7 * w, to: thisMonday)!
            weeks.append((0..<7).map { cal.date(byAdding: .day, value: $0, to: monday)! })
        }
        return weeks
    }

    private func cellColor(_ day: Date) -> Color {
        let start = Calendar.current.startOfDay(for: day)
        if journaledDates.contains(start) { return .accentColor }
        if start > Calendar.current.startOfDay(for: clock.today) { return .clear }  // 미래
        return Color.secondary.opacity(0.15)
    }

    private func isToday(_ day: Date) -> Bool {
        Calendar.current.isDate(day, inSameDayAs: clock.today)
    }

    private func refreshStreakSnapshot() {
        let snap = streakProvider()
        streakCount = snap.0
        journaledDates = snap.1
    }
}
