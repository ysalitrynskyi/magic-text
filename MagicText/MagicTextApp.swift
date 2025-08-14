import SwiftUI
import AppKit
import Carbon
import Combine

// MARK: - Data Model

// This struct defines a single snippet with a unique ID, a keyword, and the text to replace it with.
struct Snippet: Identifiable, Codable, Equatable {
    var id = UUID()
    var keyword: String
    var replacement: String
}

// MARK: - Main Application State

// This class is the brain of our app. It manages the list of snippets,
// handles saving/loading, and checks for accessibility permissions.
class AppState: ObservableObject {
    @Published var snippets: [Snippet] = []
    @Published var hasAccessibilityPermissions = false
    @Published var searchText = ""

    // Computed property to filter snippets based on the search text.
    var filteredSnippets: [Snippet] {
        if searchText.isEmpty {
            return snippets
        } else {
            return snippets.filter {
                $0.keyword.localizedCaseInsensitiveContains(searchText) ||
                $0.replacement.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    init() {
        loadSnippets()
    }

    // Saves the current list of snippets to UserDefaults.
    func saveSnippets() {
        if let encoded = try? JSONEncoder().encode(snippets) {
            UserDefaults.standard.set(encoded, forKey: "snippets")
        }
    }

    // Loads snippets from UserDefaults when the app starts.
    func loadSnippets() {
        if let data = UserDefaults.standard.data(forKey: "snippets") {
            if let decoded = try? JSONDecoder().decode([Snippet].self, from: data) {
                snippets = decoded
                return
            }
        }
        // If loading fails, start with an example.
        snippets = [
            Snippet(keyword: "!sig", replacement: "Best regards,\nYevhen Salitrynskyi"),
            Snippet(keyword: "!hello", replacement: "Hello, world!")
        ]
    }
    
    // Adds a new, empty snippet to the list.
    func addSnippet() {
        searchText = ""
        snippets.insert(Snippet(keyword: "", replacement: ""), at: 0)
    }
    
    // Deletes snippets from the list.
    func deleteSnippets(at offsets: IndexSet) {
        snippets.remove(atOffsets: offsets)
        saveSnippets()
    }

    // Checks if the app has been granted Accessibility permissions.
    @objc func checkAccessibilityPermissions() {
        hasAccessibilityPermissions = AXIsProcessTrusted()
    }
    
    // Opens the Accessibility section in System Settings so the user can grant permission.
    func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
    
    // Export snippets to a JSON file.
    func exportSnippets() {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.json]
        savePanel.nameFieldStringValue = "MagicText_Snippets.json"
        
        if savePanel.runModal() == .OK {
            if let url = savePanel.url {
                do {
                    let data = try JSONEncoder().encode(snippets)
                    try data.write(to: url)
                } catch {
                    print("Error exporting snippets: \(error)")
                }
            }
        }
    }

    // Import snippets from a JSON file.
    func importSnippets() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false

        if openPanel.runModal() == .OK {
            if let url = openPanel.url {
                do {
                    let data = try Data(contentsOf: url)
                    let importedSnippets = try JSONDecoder().decode([Snippet].self, from: data)
                    self.snippets.append(contentsOf: importedSnippets)
                    saveSnippets()
                } catch {
                    print("Error importing snippets: \(error)")
                }
            }
        }
    }
}

// MARK: - Keyboard Listener Service

// This class handles the low-level keyboard monitoring.
class KeyboardListener {
    private var eventTap: CFMachPort?
    private var typedString = ""
    private var snippets: [Snippet] = []
    private static let shared = KeyboardListener() // Singleton instance
    
    private init() {} // Private initializer for singleton

    static func start(with snippets: [Snippet]) {
        shared.snippets = snippets
        if shared.eventTap != nil { return }
        
        let eventCallback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon = refcon {
                let listener = Unmanaged<KeyboardListener>.fromOpaque(refcon).takeUnretainedValue()
                if type == .keyDown {
                    return listener.handleEvent(event: event)
                }
                return Unmanaged.passRetained(event)
            }
            return Unmanaged.passRetained(event)
        }

        let eventsOfInterest: CGEventMask = (1 << CGEventType.keyDown.rawValue)
        
        shared.eventTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: eventsOfInterest, callback: eventCallback, userInfo: Unmanaged.passUnretained(shared).toOpaque())

        if let tap = shared.eventTap {
            let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            print("Keyboard listener started.")
        }
    }

    static func stop() {
        if let tap = shared.eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            shared.eventTap = nil
            print("Keyboard listener stopped.")
        }
    }
    
    static func updateSnippets(_ newSnippets: [Snippet]) {
        shared.snippets = newSnippets
    }

    private func handleEvent(event: CGEvent) -> Unmanaged<CGEvent>? {
        guard let nsEvent = NSEvent(cgEvent: event) else { return Unmanaged.passRetained(event) }
        typedString += nsEvent.characters ?? ""
        if typedString.count > 50 { typedString = String(typedString.suffix(50)) }

        for snippet in snippets {
            if !snippet.keyword.isEmpty && typedString.hasSuffix(snippet.keyword) {
                // **FIX**: Perform the replacement asynchronously on the main thread.
                // This prevents a race condition that causes an extra character to be deleted.
                DispatchQueue.main.async {
                    self.replaceKeyword(snippet: snippet)
                }
                typedString = ""
                return nil // Swallow the event to prevent the triggering character from being typed.
            }
        }
        return Unmanaged.passRetained(event)
    }
    
    private func replaceKeyword(snippet: Snippet) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let deleteDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: true)
        let deleteUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: false)
        for _ in 0..<snippet.keyword.count {
            deleteDown?.post(tap: .cgSessionEventTap)
            deleteUp?.post(tap: .cgSessionEventTap)
        }
        for char in snippet.replacement {
            let eventDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
            var unichar = char.utf16.first!
            eventDown?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unichar)
            let eventUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            eventDown?.post(tap: .cgSessionEventTap)
            eventUp?.post(tap: .cgSessionEventTap)
        }
    }
}

// MARK: - SwiftUI User Interface

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if !appState.hasAccessibilityPermissions {
                AccessibilityPermissionView()
            } else {
                SnippetListView()
            }
        }
        .onAppear(perform: appState.checkAccessibilityPermissions)
    }
}

struct SnippetListView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack {
            List {
                ForEach($appState.snippets) { $snippet in
                    if appState.filteredSnippets.contains(where: { $0.id == snippet.id }) {
                        SnippetRowView(snippet: $snippet, onDelete: {
                            if let index = appState.snippets.firstIndex(where: { $0.id == snippet.id }) {
                                appState.deleteSnippets(at: IndexSet(integer: index))
                            }
                        })
                    }
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
        .navigationTitle("MagicText Snippets")
        .searchable(text: $appState.searchText, prompt: "Search Snippets")
        .toolbar {
            ToolbarItem {
                Button(action: appState.addSnippet) {
                    Label("Add Snippet", systemImage: "plus")
                }
                .help("Add a new snippet")
            }
        }
    }
}

struct SnippetRowView: View {
    @Binding var snippet: Snippet
    var onDelete: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            TextField("!keyword", text: $snippet.keyword)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .font(.system(.body, design: .monospaced))
                .frame(width: 150)

            TextEditor(text: $snippet.replacement)
                .font(.body)
                .frame(minHeight: 50)
                .border(Color.primary.opacity(0.15), width: 1)
            
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(PlainButtonStyle())
            .help("Delete this snippet")
        }
        .padding(.vertical, 8)
    }
}


struct AccessibilityPermissionView: View {
    @EnvironmentObject var appState: AppState
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill").font(.system(size: 60)).foregroundColor(.accentColor)
            Text("Permission Required").font(.largeTitle).fontWeight(.bold)
            Text("MagicText needs Accessibility permissions to detect your keywords.\nYour keystrokes are processed locally and are never saved or sent anywhere.").multilineTextAlignment(.center).foregroundColor(.secondary)
            Button("Open System Settings", action: appState.openAccessibilitySettings).controlSize(.large)
            Button("I've granted permission, check again", action: appState.checkAccessibilityPermissions)
            Text("After granting permission in System Settings, you may need to restart MagicText.").font(.caption).foregroundColor(.secondary)
        }
        .padding(40)
    }
}

// MARK: - About Window

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().scaledToFit().frame(width: 80, height: 80)
                .shadow(radius: 5)
            Text("MagicText").font(.largeTitle).fontWeight(.bold)
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                .foregroundColor(.secondary)
            
            Text("An elegant macOS utility to supercharge your typing with custom keyword-based text snippets.")
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .frame(minHeight: 50)

            Link("View on GitHub", destination: URL(string: "https://github.com/ysalitrynskyi/magic-text")!)
                .padding(.top, 10)
            
            Text("Copyright © 2025 Yevhen Salitrynskyi (YS Progress Inc.)")
                .font(.caption).foregroundColor(.secondary)
                .padding(.top, 20)
        }
        .padding(30)
        .frame(width: 400, height: 320)
    }
}


// MARK: - Main App Structure

class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var cancellables = Set<AnyCancellable>()
    private var aboutWindow: NSWindow?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        appState.$hasAccessibilityPermissions
            .combineLatest(appState.$snippets)
            .sink { [weak self] hasPermission, snippets in
                guard let self = self else { return }
                if hasPermission {
                    KeyboardListener.start(with: self.appState.snippets)
                    KeyboardListener.updateSnippets(snippets)
                } else {
                    KeyboardListener.stop()
                }
            }
            .store(in: &cancellables)
            
        appState.checkAccessibilityPermissions()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
    
    @objc func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.contentView is NSHostingView<ContentView> }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            let window = NSWindow(
                contentRect: .zero,
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false)
            window.contentView = NSHostingView(rootView: ContentView().environmentObject(appState))
            window.center()
            window.makeKeyAndOrderFront(nil)
        }
    }
    
    // **NEW**: A reusable function to show the About window.
    @objc func openAboutWindow() {
        if aboutWindow == nil {
            let aboutView = AboutView()
            aboutWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 320),
                styleMask: [.titled, .closable],
                backing: .buffered, defer: false)
            aboutWindow?.center()
            aboutWindow?.contentView = NSHostingView(rootView: aboutView)
            aboutWindow?.isReleasedWhenClosed = false
        }
        aboutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct MagicTextApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(appDelegate.appState)
        }
        .commands {
            // The main app menu (e.g., File, Edit) commands are defined here.
            CommandGroup(after: .newItem) {
                Button("Import Snippets...", action: appDelegate.appState.importSnippets).keyboardShortcut("O", modifiers: [.command, .shift])
                Button("Export Snippets...", action: appDelegate.appState.exportSnippets).keyboardShortcut("E", modifiers: [.command, .shift])
            }
        }
        
        // Menu Bar Scene
        MenuBarExtra("MagicText", systemImage: "wand.and.stars") {
            Button("Open MagicText") {
                appDelegate.openMainWindow()
            }.keyboardShortcut(",")
            
            // **NEW**: "About" button in the menu bar dropdown.
            Button("About MagicText") {
                appDelegate.openAboutWindow()
            }
            
            Divider()
            Button("Quit MagicText") {
                NSApp.terminate(nil)
            }.keyboardShortcut("q")
        }
    }
}
