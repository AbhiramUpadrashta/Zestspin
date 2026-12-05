//
//  Settings.swift — Zestspin
//  Preferences, themes and colours.
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import SwiftUI
import ServiceManagement

enum Zest {
    static let lemon = Color(red: 1, green: 0.88, blue: 0.3)
    static let lime = Color(red: 0.78, green: 0.96, blue: 0.2)
    static let green = Color(red: 0.12, green: 0.68, blue: 0.36)
    static let ink = Color(red: 0.06, green: 0.16, blue: 0.11)
    static let gradient = LinearGradient(colors: [lemon, lime, green], startPoint: .topLeading, endPoint: .bottomTrailing)
}

@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var theme: String { didSet { d.set(theme, forKey: "theme"); if theme == "glass" && deck != "glass" { deck = "glass" }; AppDelegate.shared?.refreshPrefsChrome() } }          // light · dark · glass
    @Published var deck: String { didSet { d.set(deck, forKey: "deck") } }             // walnut · midnight · pearl · glass
    @Published var vinyl: String { didSet { d.set(vinyl, forKey: "vinyl") } }          // black · album · picture · lemon
    @Published var size: String { didSet { d.set(size, forKey: "size"); WidgetController.shared?.resize() } }   // s · m · l
    @Published var level: String { didSet { d.set(level, forKey: "level"); WidgetController.shared?.applyLevel() } } // desktop · float
    @Published var rpm: Int { didSet { d.set(rpm, forKey: "rpm") } }
    @Published var showInfo: Bool { didSet { d.set(showInfo, forKey: "showInfo"); WidgetController.shared?.resize() } }
    @Published var grain: Bool { didSet { d.set(grain, forKey: "grain") } }
    @Published var matchAlbum: Bool { didSet { d.set(matchAlbum, forKey: "matchAlbum") } }
    @Published var source: String { didSet { d.set(source, forKey: "source"); MusicModel.shared.start() } } // auto · music · spotify
    @Published var position: String { didSet { d.set(position, forKey: "position"); if position != "free" { WidgetController.shared?.place() } } } // tl tc tr ml c mr bl bc br · free
    @Published var locked: Bool { didSet { d.set(locked, forKey: "locked") } }
    @Published var arm: String { didSet { d.set(arm, forKey: "arm") } }      // chrome · brass · copper · black · lemon
    @Published var knob: String { didSet { d.set(knob, forKey: "knob") } }   // brass · chrome · ivory · bakelite · black · jade · copper
    @Published var lyrics: Bool { didSet { d.set(lyrics, forKey: "lyrics"); MusicModel.shared.refreshLyrics(); WidgetController.shared?.resize() } }
    @Published var menuBar: Bool { didSet { d.set(menuBar, forKey: "menuBar"); AppDelegate.shared?.updateStatusItem() } }
    @Published var autoUpdate: Bool { didSet { d.set(autoUpdate, forKey: "autoUpdate") } }
    @Published var launchAtLogin: Bool {
        didSet {
            do { if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {}
        }
    }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["theme": "dark", "deck": "walnut", "vinyl": "album", "size": "m", "level": "desktop", "rpm": 33,
                              "showInfo": true, "grain": true, "matchAlbum": true, "source": "auto", "autoUpdate": true, "position": "br", "locked": false, "lyrics": true, "menuBar": false, "arm": "chrome", "knob": "brass"])
        theme = d.string(forKey: "theme")!; deck = d.string(forKey: "deck")!; vinyl = d.string(forKey: "vinyl")!
        size = d.string(forKey: "size")!; level = d.string(forKey: "level")!; rpm = d.integer(forKey: "rpm")
        showInfo = d.bool(forKey: "showInfo"); grain = d.bool(forKey: "grain"); matchAlbum = d.bool(forKey: "matchAlbum")
        source = d.string(forKey: "source")!; autoUpdate = d.bool(forKey: "autoUpdate")
        position = d.string(forKey: "position")!; locked = d.bool(forKey: "locked")
        arm = d.string(forKey: "arm")!; knob = d.string(forKey: "knob")!
        lyrics = d.bool(forKey: "lyrics"); menuBar = d.bool(forKey: "menuBar")
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var width: CGFloat { size == "s" ? 250 : size == "l" ? 420 : 344 }   // medium = the width of a macOS desktop widget
    var scheme: ColorScheme { theme == "light" ? .light : .dark }
}
