import XCTest
@testable import Xup

final class PiExtensionTests: XCTestCase {
    func testUserPackages() {
        let packages = PiExtensions.packages("""
        User packages:
          npm:@org/example (filtered)
            /tmp/Example Package
          git:github.com/org/tools
            /tmp/tools
          npm:missing
        Project packages:
          npm:other
            /tmp/other
        """, executable: "/bin/pi")
        XCTAssertEqual(packages.map(\.source), ["npm:@org/example", "git:github.com/org/tools"])
        XCTAssertEqual(packages.first?.path, "/tmp/Example Package")
        XCTAssertEqual(packages.first?.updateCommand, ["/bin/pi", "update", "npm:@org/example"])
        XCTAssertEqual(packages.last?.updateCommand, ["/bin/pi", "update", "git:github.com/org/tools"])
        XCTAssertEqual(PluginProvider.split(key: "pi/npm:@org/example")?.1, "npm:@org/example")
    }

    func testReadOnlySources() {
        for source in ["npm:@org/example@1.0", "npm:test@next", "git:github.com/org/tools@v1", "./tools", "--all", "local/example.ts"] {
            XCTAssertNil(PiExtensions(source: source, path: "/tmp/tools", executable: "/bin/pi").updateCommand)
        }
    }

    func testSinglePackageUpdate() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let exe = dir.appendingPathComponent("pi")
        let record = dir.appendingPathComponent("args")
        let script = """
        #!/bin/sh
        case "$1" in
          --help) echo 'pi install, pi update' ;;
          list) printf 'User packages:\\n  npm:@org/test\\n    /tmp/test\\nProject packages:\\n  npm:other\\n    /tmp/other\\n' ;;
          update) printf '%s\\n' "$@" > '\(record.path)' ;;
          *) exit 1 ;;
        esac
        """
        try script.write(to: exe, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: exe.path)
        try await PiExtensions.update("npm:@org/test", executables: [exe.path]) { _, _ in }
        do {
            try await PiExtensions.update("npm:other", executables: [exe.path]) { _, _ in }
            XCTFail("不应更新项目扩展")
        } catch is ShellError {}
        XCTAssertEqual(try String(contentsOf: record, encoding: .utf8), "update\nnpm:@org/test\n")
    }
}
