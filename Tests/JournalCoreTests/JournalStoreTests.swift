import XCTest
@testable import JournalCore

final class JournalStoreTests: XCTestCase {
    private var tmp: String!

    override func setUp() {
        tmp = NSTemporaryDirectory() + "jstore-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        setenv("JOURNAL_VAULT", tmp, 1)
    }
    override func tearDown() {
        unsetenv("JOURNAL_VAULT")
        try? FileManager.default.removeItem(atPath: tmp)
    }

    func test_노트없으면_템플릿생성하고_잡생각에_기록() {
        let path = JournalStore.append(text: "첫 일기", mood: "🙂", energy: 4)
        XCTAssertNotNil(path)
        let content = try! String(contentsOfFile: path!, encoding: .utf8)
        XCTAssertTrue(content.contains("# 잡생각"))
        XCTAssertTrue(content.contains("# 사이드"))
        XCTAssertTrue(content.contains("mood:: 🙂"))
        // 잡생각이 사이드보다 앞
        let j = content.range(of: "# 잡생각")!.lowerBound
        let s = content.range(of: "# 사이드")!.lowerBound
        XCTAssertTrue(j < s)
    }

    func test_두번저장하면_잡생각에_누적() {
        _ = JournalStore.append(text: "하나", mood: "🙂", energy: 3)
        let path = JournalStore.append(text: "둘", mood: "😄", energy: 5)!
        let content = try! String(contentsOfFile: path, encoding: .utf8)
        XCTAssertEqual(content.components(separatedBy: "mood::").count - 1, 2)
    }
}
