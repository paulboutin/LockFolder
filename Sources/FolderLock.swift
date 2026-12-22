import Foundation
import Darwin

struct LockError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private let files = FileManager.default

// lstat keeps links as links, including broken links. Change time catches edits
// that restore the previous modification date.
private struct Stamp: Equatable {
    let device: dev_t
    let inode: ino_t
    let kind: mode_t
    let size: off_t
    let seconds: Int
    let nanos: Int

    init(_ url: URL) throws {
        var s = stat()
        guard lstat(url.path, &s) == 0 else {
            throw LockError("Couldn’t inspect “\(url.lastPathComponent)”. \(String(cString: strerror(errno)))")
        }
        device = s.st_dev
        inode = s.st_ino
        kind = s.st_mode & S_IFMT
        size = s.st_size
        seconds = s.st_ctimespec.tv_sec
        nanos = s.st_ctimespec.tv_nsec
    }
}

private struct Tree: Equatable {
    var entries: [String: Stamp] = [:]
    var bytes: Int64 = 0

    init(_ root: URL) throws {
        let device = try Stamp(root).device
        try visit(root, relative: "", device: device)
    }

    private mutating func visit(_ url: URL, relative: String, device: dev_t) throws {
        let stamp = try Stamp(url)
        guard stamp.device == device, entries[relative] == nil else {
            throw LockError("Found another mounted disk or a duplicate name inside “\(url.lastPathComponent)”.")
        }
        entries[relative] = stamp
        switch stamp.kind {
        case S_IFDIR:
            for name in try files.contentsOfDirectory(atPath: url.path) {
                try visit(url.appendingPathComponent(name, isDirectory: false),
                          relative: relative.isEmpty ? name : relative + "/" + name, device: device)
            }
        case S_IFREG: bytes += stamp.size
        case S_IFLNK: break
        default: throw LockError("“\(relative)” is a special file. Close any apps using this folder and try again.")
        }
    }

    func compare(_ source: URL, _ copy: URL) throws {
        let other = try Tree(copy)
        guard entries.count == other.entries.count else {
            throw LockError("The number of files changed during copying.")
        }
        for (path, item) in entries {
            let original = source.appendingPathComponent(path, isDirectory: false)
            let duplicate = copy.appendingPathComponent(path, isDirectory: false)
            let mismatch = LockError("Couldn’t verify “\(path)”. Close files in this folder and try again.")
            guard let saved = other.entries[path], saved.kind == item.kind else { throw mismatch }
            if item.kind == S_IFREG {
                guard item.size == saved.size, try sameBytes(original, duplicate) else { throw mismatch }
                let fork = "/..namedfork/rsrc"
                if files.fileExists(atPath: original.path + fork) {
                    guard try sameBytes(URL(fileURLWithPath: original.path + fork),
                                        URL(fileURLWithPath: duplicate.path + fork)) else { throw mismatch }
                }
            } else if item.kind == S_IFLNK {
                let target = try files.destinationOfSymbolicLink(atPath: original.path)
                let savedTarget = try files.destinationOfSymbolicLink(atPath: duplicate.path)
                guard target.utf8.elementsEqual(savedTarget.utf8) else { throw mismatch }
            }
        }
    }

    private func sameBytes(_ a: URL, _ b: URL) throws -> Bool {
        let left = try FileHandle(forReadingFrom: a)
        defer { try? left.close() }
        let right = try FileHandle(forReadingFrom: b)
        defer { try? right.close() }
        while true {
            let block = try left.read(upToCount: 1024 * 1024)
            guard try right.read(upToCount: 1024 * 1024) == block else { return false }
            if block?.isEmpty != false { return true }
        }
    }
}

struct VerifiedImage {
    let source: URL
    let image: URL
    fileprivate let original: Tree
    fileprivate let sealed: Stamp
    var containsLinks: Bool { original.entries.values.contains { $0.kind == S_IFLNK } }

    // Recheck both items immediately before sending the original to Trash.
    func trashOriginal() throws {
        guard try Tree(source) == original, try Stamp(image) == sealed else {
            throw LockError("The folder or image changed after verification. Both were left in place. Review them in Finder.")
        }
        try files.trashItem(at: source, resultingItemURL: nil)
    }
}

enum FolderLock {
    struct Outcome {
        let verified: VerifiedImage
        let trashError: String?
    }

    static func lock(_ source: URL, password: String, moveToTrash: Bool = true,
                     progress: (String) -> Void) throws -> Outcome {
        let verified = try create(source, password: password, progress: progress)
        if moveToTrash {
            progress("Moving original to Trash…")
            do {
                try verified.trashOriginal()
            } catch {
                // The encrypted copy succeeded. Keep it and tell the user about the original.
                return Outcome(verified: verified, trashError: error.localizedDescription)
            }
        }
        return Outcome(verified: verified, trashError: nil)
    }

    static func destination(for source: URL) -> URL {
        source.deletingLastPathComponent().appendingPathComponent(source.lastPathComponent + ".asif", isDirectory: false)
    }

    static func validate(_ source: URL) throws {
        let root = try Stamp(source)
        let home = files.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
        let path = source.resolvingSymlinksInPath().path
        guard root.kind == S_IFDIR, path != "/", path != home, !home.hasPrefix(path + "/"),
              root.device == (try Stamp(source.deletingLastPathComponent())).device,
              try source.resourceValues(forKeys: [.isPackageKey]).isPackage != true else {
            throw LockError("Choose a regular folder. Disks, apps, aliases and your entire home folder aren’t supported.")
        }
        guard !files.fileExists(atPath: destination(for: source).path) else {
            throw LockError("“\(destination(for: source).lastPathComponent)” already exists. Rename it or move it before trying again.")
        }
    }

    static func passwordIssue(_ password: String, confirmation: String) -> String? {
        guard password.count >= 8 else { return "Use at least 8 characters." }
        guard password.utf8.count <= 255, !password.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return "Use a single line of up to 255 UTF-8 bytes with no control characters."
        }
        guard password.utf8.elementsEqual(confirmation.utf8) else { return "The passwords don’t match." }
        return nil
    }

    static func create(_ source: URL, password: String, progress: (String) -> Void) throws -> VerifiedImage {
        if let issue = passwordIssue(password, confirmation: password) { throw LockError(issue) }
        try validate(source)
        progress("Checking the folder…")
        let original = try Tree(source)
        let target = destination(for: source)
        let stage = source.deletingLastPathComponent().appendingPathComponent(".LockFolder-" + UUID().uuidString)
        try files.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let image = stage.appendingPathComponent("Encrypted.asif")
        // Keep the backing file if macOS could not eject a busy volume.
        var canRemove = true
        defer {
            if canRemove { unlink(image.path); rmdir(stage.path) }
        }

        progress("Creating the encrypted image…")
        let capacity = max(64_000_000_000, original.bytes * 2 + Int64(original.entries.count) * 16384)
        let shortName = String(source.lastPathComponent.prefix(48)).replacingOccurrences(of: ":", with: "-")
        let name = shortName.hasPrefix("-") ? "Locked " + shortName : shortName
        try disk(["image", "create", "blank", "--encrypt", "--format", "ASIF",
                  "--size", String(capacity), "--volumeName", name, image.path], password: password)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: image.path)
        let info = try disk(["image", "info", "--plist", image.path], password: password)
        let plist = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        guard let crypto = plist?["Encryption Info"] as? [String: Any],
              crypto["Is Encrypted"] as? Int == 1, crypto["Key Size"] as? Int == 256,
              (crypto["Encryption Method"] as? String)?.hasPrefix("AES") == true else {
            throw LockError("macOS couldn’t confirm AES-256 encryption.")
        }

        progress("Copying files…")
        try mounted(image, password, readOnly: false, canRemove: &canRemove) { volume in
            try files.copyItem(at: source, to: volume.appendingPathComponent(source.lastPathComponent))
        }
        // Finish all Finder metadata changes before the read-only verification and stamp.
        try LockedFolderIcon.apply(to: image)
        progress("Reopening and comparing files…")
        try mounted(image, password, readOnly: true, canRemove: &canRemove) { volume in
            try original.compare(source, volume.appendingPathComponent(source.lastPathComponent))
        }
        guard try Tree(source) == original else {
            throw LockError("The folder changed during copying. Close open files and try again.")
        }
        guard renamex_np(image.path, target.path, UInt32(RENAME_EXCL)) == 0 else {
            throw LockError("Couldn’t save “\(target.lastPathComponent)”. \(String(cString: strerror(errno)))")
        }
        return try VerifiedImage(source: source, image: target, original: original, sealed: Stamp(target))
    }

    private static func mounted(_ image: URL, _ password: String, readOnly: Bool, canRemove: inout Bool,
                                work: (URL) throws -> Void) throws {
        let parent = files.temporaryDirectory.appendingPathComponent("LockFolder-" + UUID().uuidString)
        try files.createDirectory(at: parent, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { rmdir(parent.path) }
        let point = parent.appendingPathComponent("volume")
        // macOS 26 requires an existing mount point. Leave it unwritable when
        // unmounted so an unexpected eject cannot redirect copies onto the host.
        try files.createDirectory(at: point, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o500])
        defer { rmdir(point.path) }
        let flags = readOnly ? ["--readOnly"] : []
        try disk(["image", "attach", "--nobrowse", "--mountPoint", point.path] + flags + [image.path], password: password)
        canRemove = false
        let volume = try Stamp(point)
        guard volume.device != (try Stamp(parent)).device else {
            throw LockError("macOS didn’t mount the encrypted image.")
        }
        let result = Result { try work(point) }
        for attempt in 1...3 {
            guard (try? Stamp(point).device) == volume.device else {
                throw LockError("The temporary volume disappeared. The unfinished image is at \(image.path).")
            }
            do {
                try disk(["eject", point.path])
                canRemove = true
                break
            } catch {
                if attempt == 3 {
                    throw LockError("Couldn’t eject the temporary volume at \(point.path). Close open files and eject it in Disk Utility before removing \(image.path). \(error.localizedDescription)")
                }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        try result.get()
    }

    @discardableResult
    private static func disk(_ arguments: [String], password: String? = nil) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = arguments + (password == nil ? [] : ["--stdinpassphrase"])
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        try process.run()
        if let password {
            input.fileHandleForWriting.write(Data((password + "\n").utf8))
        }
        input.fileHandleForWriting.closeFile()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw LockError(String(decoding: data.suffix(1200), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return data
    }
}
