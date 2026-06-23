import AppKit
import JournalCore

// GUI 없이 쓰기 로직만 검증 (CI / 수동 확인용)
if CommandLine.arguments.contains("--selftest") {
    SelfTest.run()
    exit(0)
}

// vault 해석 결과만 출력 (설정 확인용)
if CommandLine.arguments.contains("--resolve") {
    print(JournalStore.resolveVault() ?? "(nil — vault 미설정)")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // Dock 아이콘 없음 — 메뉴바 에이전트
app.run()
