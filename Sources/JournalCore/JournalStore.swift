import Foundation

/// Obsidian vault 의 "오늘 데일리 노트" `# 잡생각` 섹션에 일기 항목을 append 한다.
///
/// vault 경로 해석 순서:
///   1. 환경변수 `JOURNAL_VAULT`
///   2. 설정 파일 `~/.config/obsidian-journal/vault` (절대경로 한 줄)
///   3. iCloud Obsidian 자동 탐지 (`~/Library/Mobile Documents/iCloud~md~obsidian/Documents` 아래 vault 가 하나면)
public enum JournalStore {
    private static var home: String { NSHomeDirectory() }

    // MARK: - vault 해석

    public static func resolveVault() -> String? {
        if let env = ProcessInfo.processInfo.environment["JOURNAL_VAULT"], !env.isEmpty {
            return env
        }
        let cfg = (home as NSString).appendingPathComponent(".config/obsidian-journal/vault")
        if let text = try? String(contentsOfFile: cfg, encoding: .utf8),
           let line = text.split(separator: "\n")
               .map({ $0.trimmingCharacters(in: .whitespaces) })
               .first(where: { !$0.isEmpty }) {
            return (line as NSString).expandingTildeInPath
        }
        return autodetectObsidianVault()
    }

    /// iCloud Obsidian Documents 아래에 vault 가 정확히 하나면 그 경로를 쓴다.
    private static func autodetectObsidianVault() -> String? {
        let docs = (home as NSString)
            .appendingPathComponent("Library/Mobile Documents/iCloud~md~obsidian/Documents")
        guard let subs = try? FileManager.default.contentsOfDirectory(atPath: docs) else { return nil }
        let dirs = subs.filter { !$0.hasPrefix(".") }
            .map { (docs as NSString).appendingPathComponent($0) }
            .filter {
                var isDir: ObjCBool = false
                return FileManager.default.fileExists(atPath: $0, isDirectory: &isDir) && isDir.boolValue
            }
        return dirs.count == 1 ? dirs.first : nil
    }

    // MARK: - 날짜 유틸 (로컬 시간대)

    public static func todayStamp() -> String { stamp("yyyy-MM-dd") }
    static func nowHM() -> String { stamp("HH:mm") }

    private static func stamp(_ fmt: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = fmt
        return f.string(from: Date())
    }

    // MARK: - 저장 (성공 시 파일 경로, vault 미해석/쓰기 실패 시 nil)

    @discardableResult
    public static func append(text: String, mood: String, energy: Int) -> String? {
        guard let vault = resolveVault() else { return nil }
        let path = (vault as NSString).appendingPathComponent(todayStamp() + ".md")
        var content = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            content = newNoteTemplate(vault: vault)
        }
        let entry = entryBlock(text: text, mood: mood, energy: energy)
        content = insertUnderJabsaenggak(content, entry: entry)
        do {
            try content.write(toFile: path, atomically: true, encoding: .utf8)
            return path
        } catch {
            return nil
        }
    }

    // MARK: - 항목 블록

    private static func entryBlock(text: String, mood: String, energy: Int) -> String {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return "**\(nowHM())**  `mood:: \(mood)` · `energy:: \(energy)`\n\(body)"
    }

    // MARK: - # 잡생각 섹션 끝에 삽입 (없으면 생성)

    static func insertUnderJabsaenggak(_ content: String, entry: String) -> String {
        let lines = content.components(separatedBy: "\n")
        guard let h = lines.firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == "# 잡생각"
        }) else {
            // 섹션이 없으면(아웃라이어 노트) 맨 끝에 섹션째 추가
            var c = content
            if !c.hasSuffix("\n") { c += "\n" }
            return c + "\n# 잡생각\n\n" + entry + "\n"
        }

        // # 잡생각 다음의 첫 최상위 헤딩(# ...) = 섹션 끝
        var end = lines.count
        var i = h + 1
        while i < lines.count {
            if lines[i].hasPrefix("# ") { end = i; break }
            i += 1
        }

        var head = Array(lines[0..<end])
        // 섹션 내 후행 빈 줄 정리
        while let last = head.last,
              last.trimmingCharacters(in: .whitespaces).isEmpty,
              head.count > h + 1 {
            head.removeLast()
        }
        head.append("")  // 직전 항목과의 구분 빈 줄
        head.append(contentsOf: entry.components(separatedBy: "\n"))
        head.append("")  // 다음 헤딩과의 구분 빈 줄
        head.append(contentsOf: lines[end..<lines.count])
        return head.joined(separator: "\n")
    }

    // MARK: - 신규 노트 템플릿 (daily-note 워크플로와 호환: nav + 4섹션)

    static func newNoteTemplate(vault: String) -> String {
        let nav = prevNavLine(vault: vault)
        let navPart = nav.isEmpty ? "" : nav + "\n\n"
        return navPart
            + "# 팔로업\n```tasks\nnot done\n```\n\n"
            + "# 일\n- 오전\n- 오후\n\n"
            + "# 잡생각\n\n"
            + "# 사이드\n"
    }

    /// vault 의 직전 실재 데일리(YYYY-MM-DD.md)로 가는 nav 한 줄. 없으면 빈 문자열.
    static func prevNavLine(vault: String) -> String {
        let today = todayStamp()
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: vault) else { return "" }
        let re = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}\\.md$")
        let dates = items.compactMap { name -> String? in
            let r = NSRange(name.startIndex..., in: name)
            guard re.firstMatch(in: name, range: r) != nil else { return nil }
            return String(name.dropLast(3))  // strip .md
        }
        let prev = dates.filter { $0 < today }.sorted().last
        return prev.map { "🔗 ⟵ [[\($0)]]" } ?? ""
    }
}
