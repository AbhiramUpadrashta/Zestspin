//
//  Prefs.swift — Zestspin
//  Preferences and About, in White, Black or Liquid Glass.
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import SwiftUI
import AppKit

@MainActor
final class PrefsState: ObservableObject {
    static let shared = PrefsState()
    @Published var tab = 0
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(); v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active; return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PrefsView: View {
    @ObservedObject var s = Settings.shared
    @ObservedObject var st = PrefsState.shared
    @ObservedObject var music = MusicModel.shared
    private let tabs = [("General", "slider.horizontal.3"), ("Turntable", "opticaldisc"), ("Music", "music.note"), ("About", "info.circle")]

    var glass: Bool { s.theme == "glass" }
    var light: Bool { s.theme == "light" }
    var card: Color { glass ? .white.opacity(0.16) : light ? .white : .white.opacity(0.05) }
    var line: Color { glass ? .white.opacity(0.45) : light ? .black.opacity(0.08) : .white.opacity(0.08) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            ScrollView { content.padding(28).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .frame(width: 720, height: 600)
        .background(background)
        .preferredColorScheme(s.scheme)
        .animation(.easeInOut(duration: 0.25), value: st.tab)
        .animation(.easeInOut(duration: 0.3), value: s.theme)
    }

    @ViewBuilder private var background: some View {
        if glass {
            ZStack {
                VisualEffect()
                LinearGradient(colors: [Zest.lemon.opacity(0.35), Zest.lime.opacity(0.25), Zest.green.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Zest.lime.opacity(0.35)).frame(width: 300).blur(radius: 80).offset(x: 220, y: -160)
                Circle().fill(Zest.lemon.opacity(0.35)).frame(width: 260).blur(radius: 80).offset(x: -260, y: 180)
            }
        } else if light { LinearGradient(colors: [Color(red: 0.99, green: 0.99, blue: 0.95), Color(red: 0.95, green: 0.98, blue: 0.9)], startPoint: .top, endPoint: .bottom) }
        else { LinearGradient(colors: [Color(red: 0.04, green: 0.07, blue: 0.05), Color(red: 0.01, green: 0.02, blue: 0.015)], startPoint: .top, endPoint: .bottom) }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Zestspin").font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("by Mr Zestaro & Co").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.padding(.bottom, 18).padding(.top, 30)
            ForEach(Array(tabs.enumerated()), id: \.offset) { i, t in
                Button { st.tab = i } label: {
                    HStack(spacing: 10) {
                        Image(systemName: t.1).frame(width: 20)
                        Text(t.0).font(.system(size: 13.5, weight: .semibold))
                        Spacer()
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .foregroundStyle(st.tab == i ? Zest.ink : .primary)
                    .background(RoundedRectangle(cornerRadius: 10).fill(st.tab == i ? AnyShapeStyle(Zest.gradient) : AnyShapeStyle(Color.clear)))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
            Text("v\(Updater.shared.currentVersion)").font(.caption2).foregroundStyle(.secondary).padding(.bottom, 16)
        }
        .padding(.horizontal, 14)
        .frame(width: 200)
        .background(glass ? Color.white.opacity(0.08) : light ? Color.black.opacity(0.03) : Color.white.opacity(0.03))
    }

    @ViewBuilder private var content: some View {
        switch st.tab {
        case 1: turntable
        case 2: musicTab
        case 3: about
        default: general
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).tracking(1.2)
            VStack(alignment: .leading, spacing: 14) { c() }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(line))
        }
    }

    private func swatches(_ value: Binding<String>, _ items: [(String, String)]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 8)], alignment: .leading, spacing: 12) {
            ForEach(items, id: \.0) { k, label in
                Button { withAnimation(.spring(response: 0.35)) { value.wrappedValue = k } } label: {
                    VStack(spacing: 7) {
                        Group {
                            if k == "logo" { Image(nsImage: NSApp.applicationIconImage).resizable() }
                            else { MetalButtonFace(metal: k == "match" ? (items.first?.1 == "Buttons" ? s.knobMetal : s.arm) : k, icon: k == "match" ? "link" : "", size: 34) }
                        }
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(.black.opacity(0.3)))
                            .padding(4)
                            .overlay(Circle().strokeBorder(Zest.lime, lineWidth: value.wrappedValue == k ? 2.5 : 0))
                            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                        Text(label).font(.system(size: 11, weight: value.wrappedValue == k ? .bold : .medium))
                    }
                    .frame(width: 60).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private func chips(_ value: Binding<String>, _ items: [(String, String, String)]) -> some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { k, label, icon in
                Button { withAnimation(.spring(response: 0.35)) { value.wrappedValue = k } } label: {
                    VStack(spacing: 6) {
                        Image(systemName: icon).font(.system(size: 18))
                        Text(label).font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .foregroundStyle(value.wrappedValue == k ? Zest.ink : .primary)
                    .background(RoundedRectangle(cornerRadius: 12).fill(value.wrappedValue == k ? AnyShapeStyle(Zest.gradient) : AnyShapeStyle(line.opacity(0.5))))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private var title: some View {
        Text(["General", "Turntable", "Music", "About"][st.tab]).font(.system(size: 26, weight: .bold, design: .rounded)).padding(.bottom, 6)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 22) {
            title
            section("Theme") {
                chips($s.theme, [("light", "White", "sun.max.fill"), ("dark", "Black", "moon.fill"), ("glass", "Liquid Glass", "drop.fill")])
            }
            section("Widget") {
                chips($s.level, [("desktop", "On the desktop", "menubar.dock.rectangle"), ("float", "Above windows", "macwindow.on.rectangle")])
                chips($s.size, [("s", "Small", "circle.circle"), ("m", "Medium", "circle.circle.fill"), ("l", "Large", "record.circle")])
                Toggle("Show song title and controls", isOn: $s.showInfo)
                Toggle("Show synced lyrics under the record", isOn: $s.lyrics)
            }
            section("Position") {
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 6) {
                        ForEach([["tl","tc","tr"],["ml","c","mr"],["bl","bc","br"]], id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(row, id: \.self) { k in
                                    Button { s.position = k } label: {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(s.position == k ? AnyShapeStyle(Zest.gradient) : AnyShapeStyle(Color.primary.opacity(0.08)))
                                            .frame(width: 46, height: 30)
                                            .overlay(Circle().fill(s.position == k ? Zest.ink : Color.primary.opacity(0.35)).frame(width: 7, height: 7))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(8).background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(s.position == "free" ? "Free — stays where you dropped it" : "Snapped to a corner or edge of your screen")
                            .font(.callout).foregroundStyle(.secondary)
                        Text("Drag the deck anywhere and it stays there.").font(.callout).foregroundStyle(.secondary)
                        Toggle("Lock position", isOn: $s.locked)
                    }
                }
            }
            section("App") {
                Toggle("Open Zestspin when I log in", isOn: $s.launchAtLogin)
                Toggle("Show Zestspin in the menu bar", isOn: $s.menuBar)
                Text("Right-click the turntable, or click its little logo, for every option.").font(.callout).foregroundStyle(.secondary)
                Toggle("Check for updates automatically", isOn: $s.autoUpdate)
            }
        }
    }

    private var turntable: some View {
        VStack(alignment: .leading, spacing: 22) {
            title
            HStack { Spacer(); TurntableView(preview: true).scaleEffect(0.62).frame(width: s.width * 0.62 + 20, height: s.width * 0.62 * 1.15); Spacer() }
            section("Deck") {
                chips($s.deck, [("walnut", "Walnut", "rectangle.fill"), ("midnight", "Midnight", "rectangle.fill"), ("pearl", "Pearl", "rectangle"), ("teak", "Teak", "rectangle.fill"), ("leather", "Oxblood", "rectangle.fill"), ("glass", "Glass", "drop")])
            }
            section("Tonearm") {
                swatches($s.arm, [("chrome", "Chrome"), ("silver", "Silver"), ("gold", "Gold"), ("brass", "Brass"), ("copper", "Copper"), ("red", "Red"), ("black", "Black"), ("white", "White"), ("lemon", "Lemon")])
            }
            section("Buttons & trim") {
                swatches($s.knob, [("match", "Tonearm"), ("chrome", "Chrome"), ("silver", "Silver"), ("gold", "Gold"), ("brass", "Brass"), ("copper", "Copper"), ("red", "Red"), ("black", "Black"), ("white", "White"), ("ivory", "Ivory"), ("bakelite", "Bakelite"), ("jade", "Jade"), ("lemon", "Lemon")])
            }
            section("Preferences button") {
                swatches($s.logo, [("match", "Buttons"), ("logo", "App logo"), ("chrome", "Chrome"), ("silver", "Silver"), ("gold", "Gold"), ("red", "Red"), ("black", "Black"), ("white", "White"), ("lemon", "Lemon")])
            }
            section("Glass colour") {
                HStack(spacing: 10) {
                    ForEach(["", "#FFFFFF", "#E5484D", "#F5C542", "#B8F35A", "#3DD68C", "#4DA3FF", "#9B6BFF", "#FF7AC6", "#1A1A1A"], id: \.self) { h in
                        Button { s.glassTint = h; if s.deck != "glass" { s.deck = "glass" } } label: {
                            Circle().fill(Color(hex: h) ?? Color.clear)
                                .overlay(h.isEmpty ? Image(systemName: "circle.slash").font(.system(size: 18)).foregroundStyle(.secondary) : nil)
                                .frame(width: 28, height: 28)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.25)))
                                .padding(3)
                                .overlay(Circle().strokeBorder(Zest.lime, lineWidth: s.glassTint == h ? 2.5 : 0))
                        }.buttonStyle(.plain)
                    }
                    ColorPicker("", selection: Binding(get: { Color(hex: s.glassTint) ?? .white }, set: { s.glassTint = $0.hex; if s.deck != "glass" { s.deck = "glass" } }), supportsOpacity: false)
                        .labelsHidden().help("Pick any colour")
                }
                HStack { Text("Strength").foregroundStyle(.secondary); Slider(value: $s.glassAlpha, in: 0.05...0.7).frame(width: 240) }
                Text("Tints the see-through Glass deck. Choosing a colour switches the deck to Glass.").font(.callout).foregroundStyle(.secondary)
            }
            section("Record") {
                chips($s.vinyl, [("black", "Classic", "circle.fill"), ("album", "Album colour", "paintpalette.fill"), ("picture", "Picture disc", "photo.circle.fill"), ("lemon", "Lemon", "sun.max.circle.fill")])
                Picker("Speed (RPM)", selection: $s.rpm) { Text("16").tag(16); Text("22").tag(22); Text("33⅓").tag(33); Text("45").tag(45); Text("78").tag(78) }.pickerStyle(.segmented).frame(width: 330).help("Record speed in RPM")
                Toggle("Match the light and deck colour to the album art", isOn: $s.matchAlbum)
                Toggle("Vintage film grain", isOn: $s.grain)
            }
        }
    }

    private var musicTab: some View {
        VStack(alignment: .leading, spacing: 22) {
            title
            section("Play from") {
                chips($s.source, [("auto", "Any app", "sparkles"), ("music", "Apple Music", "music.note"), ("spotify", "Spotify", "waveform")])
                Text("“Any app” follows whatever is playing on your Mac — Apple Music, Spotify, JioSaavn (app or browser), YouTube Music and more. Drop the tonearm to play; lift it to pause. Apple Music and Spotify start quietly in the background when nothing is playing.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            section("Now playing") {
                HStack(spacing: 14) {
                    Group {
                        if let a = music.artwork { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill) }
                        else { ZStack { Zest.gradient; Image(systemName: "music.note").foregroundStyle(Zest.ink) } }
                    }.frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading) {
                        Text(music.hasMedia ? music.title : "Nothing playing").font(.headline).lineLimit(1)
                        Text(music.hasMedia ? music.artist : "Start a song in any music app").foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button { music.isPlaying ? music.togglePlay() : music.playOrStart() } label: { Image(systemName: music.isPlaying ? "pause.fill" : "play.fill").frame(width: 30, height: 22) }
                }
            }
            section("Access") {
                Text("To play and pause Apple Music and Spotify, macOS asks once for permission. If you said no, turn Zestspin on in Privacy & Security → Automation.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Automation settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!) }
                    Button("Open JioSaavn") { NSWorkspace.shared.open(URL(string: "https://www.jiosaavn.com/")!) }
                }
            }
        }
    }

    private var about: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 110, height: 110).shadow(color: Zest.lime.opacity(0.5), radius: 20)
            Text("Zestspin").font(.system(size: 34, weight: .bold, design: .rounded))
            Text("Version \(Updater.shared.currentVersion)").foregroundStyle(.secondary)
            Text("A vintage turntable for your desktop. Drop the needle to play.").multilineTextAlignment(.center).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button { Updater.shared.check(userInitiated: true) } label: { Label("Check for Updates", systemImage: "arrow.down.circle.fill").padding(.horizontal, 6) }
                    .buttonStyle(.borderedProminent).tint(Zest.green)
                Button("Website") { NSWorkspace.shared.open(AppDelegate.website) }
                Button("Mr Zestaro & Co") { NSWorkspace.shared.open(URL(string: "https://zestaro.foo.ng/")!) }
            }
            Toggle("Check for updates automatically", isOn: $s.autoUpdate).padding(.top, 4)
            Spacer(minLength: 10)
            Text("Made with 🍋 by Mr Zestaro & Co · Abhiram Upadrashta\nMIT License · Now-playing via MediaRemoteAdapter (BSD-3-Clause)")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
