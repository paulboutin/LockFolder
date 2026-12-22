import Foundation

func expectFailure(_ label: String, _ action: () throws -> Void) {
    do { try action(); fatalError("Unexpected success: \(label)") }
    catch { print("PASS \(label) — \(error.localizedDescription)") }
}

@main
enum Integration {
    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("FolderLockTest-\(UUID())")
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        print(root.path)
        let source = root.appendingPathComponent("Q4 John's 🗝️ & $reports.v2")
        try files.createDirectory(at: source.appendingPathComponent("empty"), withIntermediateDirectories: true)
        let original = source.appendingPathComponent(".data")
        try Data(repeating: 65, count: 2_123_123).write(to: original)
        try Data("resource".utf8).write(to: URL(fileURLWithPath: original.path + "/..namedfork/rsrc"))
        try files.createSymbolicLink(atPath: source.appendingPathComponent("broken").path, withDestinationPath: "../missing")
        let alias = root.appendingPathComponent("symlink")
        try files.createSymbolicLink(at: alias, withDestinationURL: source)
        let password = "  têst $écreT 🔑  "
        precondition(FolderLock.passwordIssue("abcdefgh", confirmation: "abcdefgH") != nil)
        precondition(FolderLock.passwordIssue("abc\n12345", confirmation: "abc\n12345") != nil)
        expectFailure("symlink root") { try FolderLock.validate(alias) }
        expectFailure("short password") { _ = try FolderLock.create(source, password: "no") { _ in } }
        let kept = try FolderLock.lock(source, password: password, moveToTrash: false) { print($0) }
        precondition(kept.trashError == nil && files.fileExists(atPath: original.path))
        let result = kept.verified
        precondition(result.containsLinks)
        let metadata = try result.image.resourceValues(forKeys: [.hasHiddenExtensionKey])
        guard metadata.hasHiddenExtension == true,
              files.fileExists(atPath: result.image.path + "/..namedfork/rsrc") else {
            print("FAIL missing Finder icon or visible extension")
            try files.removeItem(at: root)
            exit(1)
        }
        print("PASS hidden image extension and custom Finder icon resource")
        print("PASS encryption, read-only remount and content verification")
        expectFailure("collision") { try FolderLock.validate(source) }
        for (key, valid) in [("wrong password", false), (password, true)] {
            let process = Process(), input = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
            process.arguments = ["image", "info", "--stdinpass", result.image.path]
            process.standardInput = input
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            input.fileHandleForWriting.write(Data(key.utf8))
            input.fileHandleForWriting.closeFile()
            process.waitUntilExit()
            precondition((process.terminationStatus == 0) == valid)
        }
        print("PASS wrong and correct password without newline")
        try Data("new".utf8).write(to: original)
        expectFailure("late edit") { try result.trashOriginal() }
        precondition(files.fileExists(atPath: original.path))
        let empty = root.appendingPathComponent("-Empty")
        try files.createDirectory(at: empty, withIntermediateDirectories: false)
        let another = try FolderLock.create(empty, password: password) { _ in }
        try files.removeItem(at: another.image)
        expectFailure("missing image") { try another.trashOriginal() }
        precondition(files.fileExists(atPath: empty.path))
        let changed = root.appendingPathComponent("Changed")
        try files.createDirectory(at: changed, withIntermediateDirectories: false)
        let lateFile = changed.appendingPathComponent("Late.txt")
        let outcome = try FolderLock.lock(changed, password: password) { status in
            if status == "Moving original to Trash…" {
                precondition(files.createFile(atPath: lateFile.path, contents: Data("late".utf8)))
            }
        }
        precondition(outcome.trashError != nil && files.fileExists(atPath: lateFile.path))
        precondition(files.fileExists(atPath: outcome.verified.image.path))
        print("PASS automatic cleanup stops on a late edit, keeping both items")
        try files.removeItem(at: root)
        print("PASS all")
    }
}
