import Foundation
import Testing
@testable import Operator

/// A ⌘-clicked link opens in the editor only when it names an existing local text file.
struct FileOpenerTests {
    @Test func parsesPathsLinesAndRejectsTheRest() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("opener-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pwd = (folder.path as NSString).standardizingPath
        let file = pwd + "/main.swift"
        try "print(1)\n".write(toFile: file, atomically: true, encoding: .utf8)
        try Data([0x89, 0x50, 0x00, 0x47]).write(to: folder.appendingPathComponent("logo.png"))

        #expect(FileOpener.textFile(file, pwd: nil)! == (file, nil))
        #expect(FileOpener.textFile("main.swift:42", pwd: pwd)! == (file, 42))
        #expect(FileOpener.textFile("main.swift:42:7", pwd: pwd)! == (file, 42))
        #expect(FileOpener.textFile("file://" + file, pwd: nil)! == (file, nil))
        #expect(FileOpener.textFile("https://example.com/main.swift", pwd: pwd) == nil)
        #expect(FileOpener.textFile("logo.png", pwd: pwd) == nil)
        #expect(FileOpener.textFile(pwd, pwd: nil) == nil)
        #expect(FileOpener.textFile("missing.swift", pwd: pwd) == nil)
    }
}
