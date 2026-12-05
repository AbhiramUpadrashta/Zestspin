//
//  Crate.swift — Zestspin
//  The record crate: flip through your albums as record sleeves and pick one to play.
//  Apple Music albums come from your library; Spotify albums and playlists you add by pasting a link.
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import SwiftUI
import AppKit

struct CrateAlbum: Identifiable, Codable, Equatable {
    var id: String { kind + ":" + title + "|" + artist + "|" + uri }
    var title: String
    var artist: String
    var kind: String            // music · spotify
    var uri: String = ""        // spotify:album:… / spotify:playlist:…
    var artURL: String = ""
}

@MainActor
final class CrateModel: ObservableObject {
    static let shared = CrateModel()
    @Published var music: [CrateAlbum] = []
    @Published var spotify: [CrateAlbum] = []
    @Published var art: [String: NSImage] = [:]
    @Published var loading = false
    @Published var message = ""
    private var loaded = false

    init() {
        if let d = UserDefaults.standard.data(forKey: "spotifyCrate"), let a = try? JSONDecoder().decode([CrateAlbum].self, from: d) { spotify = a }
        for a in spotify { fetchArt(a) }
    }

    func loadIfNeeded() { if !loaded { reload() } }

    /// Albums in your Apple Music library (newest first), up to 120, with artwork loaded in the background.
    func reload() {
        loaded = true; loading = true; message = ""
        Task.detached {
            let src = """
            tell application "Music"
              set al to album of every track of library playlist 1
              set ar to album artist of every track of library playlist 1
              set ar2 to artist of every track of library playlist 1
              return {al, ar, ar2}
            end tell
            """
            var err: NSDictionary?
            guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") != nil,
                  let d = NSAppleScript(source: src)?.executeAndReturnError(&err), d.numberOfItems == 3,
                  let al = d.atIndex(1), let ar = d.atIndex(2), let ar2 = d.atIndex(3) else {
                await MainActor.run { CrateModel.shared.loading = false; CrateModel.shared.message = "Couldn’t read your Apple Music library. Allow Zestspin in Privacy & Security → Automation, then try again." }
                return
            }
            var seen = Set<String>(), out: [CrateAlbum] = []
            let n = al.numberOfItems
            var i = n
            while i >= 1 && out.count < 120 {            // newest additions are at the end of the library
                let a = al.atIndex(i)?.stringValue ?? ""
                var who = ar.atIndex(i)?.stringValue ?? ""
                if who.isEmpty { who = ar2.atIndex(i)?.stringValue ?? "" }
                if !a.isEmpty, seen.insert(a + "|" + who).inserted { out.append(CrateAlbum(title: a, artist: who, kind: "music")) }
                i -= 1
            }
            let list = out
            await MainActor.run {
                CrateModel.shared.music = list; CrateModel.shared.loading = false
                if list.isEmpty { CrateModel.shared.message = "Your Apple Music library has no albums yet. Add albums in Music, or add Spotify albums with a link." }
            }
            for a in list { await CrateModel.loadMusicArt(a) }
        }
    }

    nonisolated static func loadMusicArt(_ a: CrateAlbum) async {
        let t = a.title.replacingOccurrences(of: "\"", with: "\\\"")
        let src = "tell application \"Music\" to get raw data of artwork 1 of (first track of library playlist 1 whose album is \"\(t)\")"
        guard let d = NSAppleScript(source: src)?.executeAndReturnError(nil).data, let img = NSImage(data: d) else { return }
        await MainActor.run { CrateModel.shared.art[a.id] = img }
    }

    // MARK: Spotify — paste a link to an album or playlist

    func addSpotify(_ link: String) {
        let s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        var uri = ""
        if s.hasPrefix("spotify:") { uri = s }
        else if let u = URL(string: s), u.host?.contains("spotify.com") == true {
            let parts = u.path.split(separator: "/").map(String.init).filter { !$0.hasPrefix("intl-") }
            if parts.count >= 2 { uri = "spotify:\(parts[0]):\(parts[1])" }
        }
        guard !uri.isEmpty else { message = "Paste a Spotify album or playlist link (Share → Copy link)."; return }
        message = "Adding…"
        let web = "https://open.spotify.com/" + uri.split(separator: ":").dropFirst().joined(separator: "/")
        Task {
            var title = "Spotify " + (uri.contains("playlist") ? "playlist" : "album"), artist = "Spotify", art = ""
            if let q = URL(string: "https://open.spotify.com/oembed?url=" + (web.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? web)),
               let r = try? await URLSession.shared.data(from: q),
               let j = try? JSONSerialization.jsonObject(with: r.0) as? [String: Any] {
                title = j["title"] as? String ?? title; art = j["thumbnail_url"] as? String ?? ""
                artist = uri.contains("playlist") ? "Playlist" : "Album"
            }
            let a = CrateAlbum(title: title, artist: artist, kind: "spotify", uri: uri, artURL: art)
            spotify.removeAll { $0.uri == uri }; spotify.insert(a, at: 0); save(); fetchArt(a); message = ""
        }
    }

    func remove(_ a: CrateAlbum) { spotify.removeAll { $0 == a }; save() }
    private func save() { if let d = try? JSONEncoder().encode(spotify) { UserDefaults.standard.set(d, forKey: "spotifyCrate") } }

    private func fetchArt(_ a: CrateAlbum) {
        guard art[a.id] == nil, let u = URL(string: a.artURL) else { return }
        Task { if let r = try? await URLSession.shared.data(from: u), let img = NSImage(data: r.0) { art[a.id] = img } }
    }

    // MARK: play

    func play(_ a: CrateAlbum) {
        if a.kind == "spotify" {
            runQuietly(app: "Spotify", id: "com.spotify.client", script: "tell application \"Spotify\" to play track \"\(a.uri)\"")
        } else {
            let t = a.title.replacingOccurrences(of: "\"", with: "\\\"")
            let src = """
            tell application "Music"
              if not (exists user playlist "Zestspin Crate") then make new user playlist with properties {name:"Zestspin Crate"}
              set pl to user playlist "Zestspin Crate"
              delete every track of pl
              duplicate (every track of library playlist 1 whose album is "\(t)") to pl
              play pl
            end tell
            """
            runQuietly(app: "Music", id: "com.apple.Music", script: src)
        }
    }

    private func runQuietly(app: String, id: String, script: String) {
        let go = { DispatchQueue.global().async { _ = NSAppleScript(source: script)?.executeAndReturnError(nil) } }
        if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            let cfg = NSWorkspace.OpenConfiguration(); cfg.activates = false; cfg.hides = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in
                DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) { _ = NSAppleScript(source: script)?.executeAndReturnError(nil) }
            }
        } else { go() }
    }
}

// MARK: - Crate window

@MainActor
enum CrateWindow {
    private static var window: NSWindow?
    static func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false; w.title = "Record Crate"; w.minSize = NSSize(width: 520, height: 420)
            w.contentView = NSHostingView(rootView: CrateView())
            w.center(); window = w
        }
        window?.isOpaque = Settings.shared.theme != "glass"
        window?.backgroundColor = Settings.shared.theme == "glass" ? .clear : .windowBackgroundColor
        CrateModel.shared.loadIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    static func close() { window?.orderOut(nil) }
}

struct CrateView: View {
    @ObservedObject var c = CrateModel.shared
    @ObservedObject var s = Settings.shared
    @State private var tab = 0
    @State private var query = ""
    @State private var link = ""

    var items: [CrateAlbum] {
        let base = tab == 0 ? c.music : c.spotify
        return query.isEmpty ? base : base.filter { ($0.title + " " + $0.artist).localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Record Crate").font(.system(size: 28, weight: .bold, design: .serif))
                Spacer()
                Picker("", selection: $tab) { Text("Apple Music").tag(0); Text("Spotify").tag(1) }.pickerStyle(.segmented).frame(width: 240).labelsHidden()
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search albums", text: $query).textFieldStyle(.plain)
                if tab == 0 { Button { c.reload() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.borderless).help("Reload library") }
            }
            .padding(10).background(RoundedRectangle(cornerRadius: 12).fill(.primary.opacity(0.06)))
            if tab == 1 {
                HStack {
                    TextField("Paste a Spotify album or playlist link", text: $link).textFieldStyle(.roundedBorder).onSubmit(add)
                    Button("Add to crate", action: add).buttonStyle(.borderedProminent).tint(Zest.green)
                }
            }
            if !c.message.isEmpty { Text(c.message).font(.callout).foregroundStyle(.secondary) }
            if c.loading && tab == 0 { HStack { ProgressView().controlSize(.small); Text("Flipping through your records…").foregroundStyle(.secondary) } }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 22)], spacing: 26) {
                    ForEach(items) { a in
                        Sleeve(a: a, art: c.art[a.id]) {
                            c.play(a)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { CrateWindow.close() }
                        }
                        .contextMenu { if a.kind == "spotify" { Button("Remove from crate") { c.remove(a) } } }
                    }
                }
                .padding(.vertical, 10).padding(.trailing, 30)
            }
        }
        .padding(.horizontal, 26).padding(.top, 34).padding(.bottom, 20)
        .frame(minWidth: 520, minHeight: 420)
        .background(background)
        .preferredColorScheme(s.scheme)
    }

    private func add() { c.addSpotify(link); link = "" }

    @ViewBuilder private var background: some View {
        if s.theme == "glass" {
            ZStack { VisualEffect(); LinearGradient(colors: [Zest.lemon.opacity(0.3), Zest.lime.opacity(0.2), Zest.green.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        } else if s.theme == "light" { Color(red: 0.99, green: 0.98, blue: 0.95) }
        else { LinearGradient(colors: [Color(red: 0.09, green: 0.06, blue: 0.04), Color(red: 0.03, green: 0.02, blue: 0.015)], startPoint: .top, endPoint: .bottom) }
    }
}

/// A record sleeve. Hover and the vinyl slides out; click to put it on the turntable.
struct Sleeve: View {
    let a: CrateAlbum, art: NSImage?, action: () -> Void
    @State private var hover = false
    @State private var picked = false
    var body: some View {
        Button {
            withAnimation(.easeIn(duration: 0.7)) { picked = true }
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { picked = false }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .leading) {
                    Disc(d: 138, vinyl: "black", art: art, tint: Zest.lime)
                        .frame(width: 138, height: 138)
                        .rotationEffect(.degrees(picked ? 400 : hover ? 40 : 0))
                        .offset(x: picked ? 150 : hover ? 34 : 6, y: picked ? -30 : 0)
                        .opacity(picked ? 0 : 1)
                        .shadow(color: .black.opacity(0.4), radius: 6, x: 2)
                    cover
                        .frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .shadow(color: .black.opacity(0.45), radius: hover ? 12 : 6, y: hover ? 8 : 4)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.12)))
                }
                .frame(width: 180, height: 140, alignment: .leading)
                Text(a.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(a.artist).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 170, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(hover ? 1.03 : 1)
        .onHover { h in withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { hover = h } }
        .help("Play \(a.title)")
    }

    @ViewBuilder private var cover: some View {
        if let art { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill) }
        else {
            ZStack {
                LinearGradient(colors: [Color(red: 0.45, green: 0.28, blue: 0.15), Color(red: 0.2, green: 0.11, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(a.title).font(.system(size: 14, weight: .bold, design: .serif)).foregroundStyle(.white.opacity(0.85)).padding(10).multilineTextAlignment(.center)
            }
        }
    }
}
