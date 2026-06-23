import Foundation
import JournalCore

/// `--selftest` 로 실행. JOURNAL_VAULT 로 지정한 폴더에 두 항목을 써서
/// 노트 생성 + # 잡생각 append + 멱등 nav 동작을 검증한다.
enum SelfTest {
    static func run() {
        guard let vault = JournalStore.resolveVault() else {
            print("vault 미해석 — JOURNAL_VAULT 를 지정하고 실행하세요. RESULT: FAIL ❌")
            return
        }
        try? FileManager.default.createDirectory(atPath: vault, withIntermediateDirectories: true)
        print("vault = \(vault)")

        // 직전 데일리 하나 미리 만들어 nav 링크 동작 확인
        try? "# 잡생각\n".write(toFile: vault + "/2026-06-21.md", atomically: true, encoding: .utf8)

        let p1 = JournalStore.append(text: "첫 번째 일기.\n오늘은 메뉴바 앱을 만들었다.", mood: "🙂", energy: 4)
        let path = JournalStore.append(text: "두 번째 항목.", mood: "😄", energy: 5)
        guard let p1, let path else {
            print("append 실패. RESULT: FAIL ❌")
            return
        }
        print("wrote: \(p1)")

        let content = (try? String(contentsOfFile: path, encoding: .utf8)) ?? "(읽기 실패)"
        print("----- \(JournalStore.todayStamp()).md -----")
        print(content)
        print("-----")

        let hasJab = content.contains("# 잡생각")
        let hasSide = content.contains("# 사이드")
        let entries = content.components(separatedBy: "mood::").count - 1
        let hasNav = content.contains("🔗 ⟵ [[2026-06-21]]")
        let jabBeforeSide = (content.range(of: "# 잡생각")?.lowerBound).flatMap { j in
            (content.range(of: "# 사이드")?.lowerBound).map { j < $0 }
        } ?? false
        print("checks: 잡생각=\(hasJab) 사이드=\(hasSide) 항목수=\(entries) nav=\(hasNav) 순서(잡생각<사이드)=\(jabBeforeSide)")
        let ok = hasJab && hasSide && entries == 2 && hasNav && jabBeforeSide
        print(ok ? "RESULT: PASS ✅" : "RESULT: FAIL ❌")
    }
}
