import SwiftUI
import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    var busy = false
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var picker: NSOpenPanel?

    func applicationWillFinishLaunching(_ notification: Notification) {
        let app = NSApplication.shared
        app.servicesProvider = self
        let menu = NSMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        app.mainMenu = menu
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        DispatchQueue.main.async { self.chooseFolder() }
        return true
    }

    private func chooseFolder() {
        guard window == nil, picker == nil else { return }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        picker = panel
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Choose Folder"
        panel.message = "Choose a folder here or right-click a folder in Finder and choose Lock Directory."
        panel.begin { [weak self] response in
            guard let self, self.picker === panel else { return }
            self.picker = nil
            guard response == .OK, let url = panel.url else { NSApp.terminate(nil); return }
            self.present(url)
        }
    }

    @objc func lockDirectory(_ pasteboard: NSPasteboard, userData: String?,
                             error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard window == nil else {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            error.pointee = "Finish the current folder first."
            return
        }
        let panel = picker
        picker = nil
        panel?.cancel(nil)
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]) as? [URL], urls.count == 1 else {
            error.pointee = "Select one folder at a time in Finder."
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return
        }
        present(urls[0])
    }

    private func present(_ source: URL) {
        let app = NSApplication.shared
        app.activate(ignoringOtherApps: true)
        do { try FolderLock.validate(source) }
        catch { showError(error.localizedDescription); return }

        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 438, height: 396),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window = panel
        panel.title = "Lock Directory"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: LockView(source: source))
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        busy ? .terminateCancel : .terminateNow
    }

    private func showError(_ reason: String) {
        let alert = NSAlert()
        alert.messageText = "Can’t lock this folder"
        alert.informativeText = reason
        alert.runModal()
        NSApp.terminate(nil)
    }
}

private struct LockView: View {
    let source: URL
    @State private var password = ""
    @State private var confirmation = ""
    @State private var moveToTrash = true
    @State private var progress = ""
    @State private var verified: VerifiedImage?
    @State private var problem: String?
    @FocusState private var field: Field?
    private enum Field { case password, confirmation }

    private var title: String {
        if problem != nil { return verified == nil ? "Couldn’t lock folder" : "Original kept" }
        if !progress.isEmpty { return "Locking folder" }
        return verified == nil ? "Lock Directory" : "Encrypted copy verified"
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 78, height: 78).accessibilityHidden(true)
            Text(title).font(.system(size: 21, weight: .semibold)).padding(.top, 10)
            Text(source.lastPathComponent)
                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                .help(source.path).padding(.top, 3)
            Spacer()
            if let problem {
                ScrollView { Text(problem).textSelection(.enabled).frame(maxWidth: .infinity) }
                    .frame(maxHeight: 95)
                Text(verified == nil ? "Your original folder was left in place." : "The original may still be readable. Check both items in Finder.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { finish() }.keyboardShortcut(.defaultAction)
            } else if !progress.isEmpty {
                ProgressView().controlSize(.small)
                Text(progress).fontWeight(.medium).padding(.top, 12)
                Text("Keep the folder unchanged until this finishes.").foregroundStyle(.secondary).padding(.top, 6)
                Spacer()
            } else if verified != nil {
                Text("The folder contains symbolic links. Files outside the folder that they point to remain unprotected.")
                Spacer()
                Button("Show in Finder") { finish() }.keyboardShortcut(.defaultAction)
            } else {
                VStack(spacing: 9) {
                    SecureField("Password (8 or more characters)", text: $password)
                        .focused($field, equals: .password)
                        .onSubmit { field = .confirmation }
                    SecureField("Confirm password", text: $confirmation)
                        .focused($field, equals: .confirmation)
                }
                .onAppear { field = .password }
                .textFieldStyle(.roundedBorder)
                Toggle("Move original to Trash after verification", isOn: $moveToTrash)
                    .toggleStyle(.checkbox).controlSize(.regular).padding(.top, 14)
                let issue = FolderLock.passwordIssue(password, confirmation: confirmation)
                if let issue, !confirmation.isEmpty {
                    Text(issue).foregroundStyle(.red).font(.callout).padding(.top, 12)
                } else {
                    Text(moveToTrash
                         ? "The original stays readable in Trash. Save your password somewhere safe. It can’t be recovered."
                         : "The original will stay unprotected beside the locked copy. Keep your password safe. It can’t be recovered.")
                        .foregroundStyle(.secondary).font(.callout).padding(.top, 12)
                }
                Spacer()
                HStack {
                    Spacer()
                    Button("Cancel") { finish() }.keyboardShortcut(.cancelAction)
                    Button("Lock Directory") { start() }.buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction).disabled(issue != nil)
                }
            }
        }
        .multilineTextAlignment(.center)
        .controlSize(.large)
        .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 22)
        .frame(width: 438, height: 396)
    }

    private func start() {
        let key = password
        let shouldTrash = moveToTrash
        password = ""
        confirmation = ""
        progress = "Checking the folder…"
        let delegate = NSApp.delegate as? AppDelegate
        delegate?.busy = true
        let close = NSApp.keyWindow?.standardWindowButton(.closeButton)
        close?.isEnabled = false
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try FolderLock.lock(source, password: key, moveToTrash: shouldTrash) { status in
                    DispatchQueue.main.async { progress = status }
                }
            }
            DispatchQueue.main.async {
                delegate?.busy = false
                close?.isEnabled = true
                progress = ""
                switch result {
                case .success(let value):
                    verified = value.verified
                    problem = value.trashError
                    if value.trashError == nil && !value.verified.containsLinks {
                        finish()
                    }
                case .failure(let error):
                    problem = error.localizedDescription
                }
            }
        }
    }

    private func finish() {
        if let verified { NSWorkspace.shared.activateFileViewerSelecting([verified.image]) }
        NSApp.terminate(nil)
    }
}
