//
//  Turntable.swift — Zestspin
//  The vintage turntable: a record you click to play/pause and turn to move through the song, a tonearm that
//  follows the song, album-coloured light, and a wood / black / pearl / glass deck.
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import SwiftUI
import AppKit

/// Turns the record with a little inertia: it spins up when music plays and coasts to a stop on pause.
@MainActor
final class Spin: ObservableObject {
    static let shared = Spin()
    @Published var angle: Double = 0
    @Published var scrub: Double = 0          // degrees the listener has turned the record by hand
    @Published var scrubbing = false
    var scrubBase: Double = 0
    var hold = false                           // record being swapped: platter stops, then spins up again                  // song position when the hand went down
    func endScrub() { angle = (angle + scrub).truncatingRemainder(dividingBy: 360); scrub = 0; scrubbing = false }
    private var velocity: Double = 0
    private var last = Date()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in MainActor.assumeIsolated { Spin.shared.step() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func step() {
        let now = Date(); let dt = min(0.05, now.timeIntervalSince(last)); last = now
        let target = MusicModel.shared.isPlaying && !scrubbing && !hold ? Double(Settings.shared.rpm) * 6 : 0
        velocity += (target - velocity) * min(1, dt * (target > velocity ? 1.8 : 1.3))
        if target == 0 && velocity < 0.4 { velocity = 0; return }
        angle = (angle + velocity * dt).truncatingRemainder(dividingBy: 360)
    }
}

struct DeckStyle {
    let top: Color, bottom: Color, trim: Color, text: Color, sub: Color, isGlass: Bool, isWood: Bool
    static func of(_ s: String) -> DeckStyle {
        switch s {
        case "midnight": return DeckStyle(top: Color(white: 0.11), bottom: Color(white: 0.03), trim: Color(white: 0.28), text: .white, sub: .white.opacity(0.6), isGlass: false, isWood: false)
        case "pearl": return DeckStyle(top: Color(red: 0.98, green: 0.97, blue: 0.93), bottom: Color(red: 0.87, green: 0.84, blue: 0.77), trim: Color(red: 0.75, green: 0.7, blue: 0.6), text: Zest.ink, sub: Zest.ink.opacity(0.6), isGlass: false, isWood: false)
        case "teak": return DeckStyle(top: Color(red: 0.68, green: 0.43, blue: 0.22), bottom: Color(red: 0.42, green: 0.23, blue: 0.1), trim: Color(red: 0.96, green: 0.82, blue: 0.52), text: Color(red: 1, green: 0.96, blue: 0.88), sub: Color(red: 1, green: 0.92, blue: 0.78).opacity(0.75), isGlass: false, isWood: true)
        case "leather": return DeckStyle(top: Color(red: 0.46, green: 0.11, blue: 0.09), bottom: Color(red: 0.21, green: 0.04, blue: 0.03), trim: Color(red: 0.92, green: 0.76, blue: 0.44), text: Color(red: 1, green: 0.94, blue: 0.86), sub: Color(red: 1, green: 0.88, blue: 0.78).opacity(0.7), isGlass: false, isWood: false)
        case "glass": return DeckStyle(top: .white.opacity(0.07), bottom: .white.opacity(0.02), trim: .white.opacity(0.28), text: .white, sub: .white.opacity(0.68), isGlass: true, isWood: false)
        default: return DeckStyle(top: Color(red: 0.47, green: 0.28, blue: 0.15), bottom: Color(red: 0.22, green: 0.12, blue: 0.06), trim: Color(red: 0.86, green: 0.7, blue: 0.4), text: Color(red: 1, green: 0.95, blue: 0.86), sub: Color(red: 1, green: 0.9, blue: 0.75).opacity(0.7), isGlass: false, isWood: true)
        }
    }
}

struct TurntableView: View {
    var preview = false
    @ObservedObject var music = MusicModel.shared
    @ObservedObject var s = Settings.shared
    @State private var dragAngle: Double?
    @State private var hover = false
    @State private var lastA: Double?
    @State private var swapping = false

    var body: some View {
        let W = s.width
        let st = DeckStyle.of(s.deck)
        let D = W * 0.64, R = D / 2
        let c = CGPoint(x: W * 0.41, y: W * 0.06 + R + W * 0.03)
        let P = CGPoint(x: c.x + R * 1.13, y: c.y - R * 0.86)
        let L = R * 1.62
        let info: CGFloat = s.showInfo ? W * 0.2 : W * 0.06
        let lyr: CGFloat = s.lyrics ? W * 0.09 : 0
        let plate: CGFloat = W * 0.06
        let H = c.y + R + W * 0.05 + info + lyr + plate
        let tint = s.matchAlbum ? music.artworkColor : Zest.lime

        ZStack(alignment: .topLeading) {
            plinth(st, tint: tint, W: W, H: H)
            // platter + glow
            Circle().fill(RadialGradient(colors: [tint.opacity(music.isPlaying ? 0.55 : 0.12), .clear], center: .center, startRadius: R * 0.6, endRadius: R * 1.35))
                .frame(width: R * 2.7, height: R * 2.7).position(c).blur(radius: 6).animation(.easeInOut(duration: 1.2), value: music.isPlaying)
                .allowsHitTesting(false)
            Circle().fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                .overlay(Strobe().padding(D * 0.004))
                .frame(width: D * 1.05, height: D * 1.05).position(c)
                .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
                .allowsHitTesting(false)
            // the record: click to play / pause, turn it to move through the song
            ZStack { SpinningDisc(d: D, vinyl: s.vinyl, art: music.artwork, tint: tint, title: music.title) }
                .frame(width: D, height: D)
                .animation(.spring(response: 0.85, dampingFraction: 0.82), value: music.title)
                .contentShape(Circle())
                .gesture(discGesture(c))
                .help("Click to play or pause · turn the record to move forward or back")
                .position(c)
            // static light reflection on the record
            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.16), .clear, .clear, .white.opacity(0.1), .clear], center: .center))
                .frame(width: D, height: D).position(c).blendMode(.screen).allowsHitTesting(false)
            ScrubBadge(W: W).position(c).allowsHitTesting(false)
            // little logo → Preferences
            if !preview {
                Button { AppDelegate.shared?.showPrefs(tab: 0) } label: {
                    Group {
                        if s.logo == "logo" {
                            Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high)
                        } else {
                            MetalButtonFace(metal: s.logoMetal, icon: "slider.horizontal.3", size: W * 0.068)
                        }
                    }
                    .frame(width: W * 0.075, height: W * 0.075)
                    .opacity(hover ? 1 : 0.85).scaleEffect(hover ? 1.06 : 1)
                }
                .buttonStyle(.plain).help("Zestspin Preferences")
                .position(x: W * 0.095, y: W * 0.09)
            }
            tonearm(P: P, L: L, c: c, R: R, W: W, st: st, tint: tint).allowsHitTesting(false)
            if s.showInfo { infoStrip(st, W: W, y: c.y + R + W * 0.05, tint: tint) }
            if !st.isGlass {
                Nameplate(W: W, metal: s.knobMetal).position(x: W / 2, y: H - plate * 0.62)
                ForEach(0..<4, id: \.self) { i in
                    Screw(d: W * 0.026, metal: s.knobMetal, turn: Double(i) * 47 + 20)
                        .position(x: i % 2 == 0 ? W * 0.04 : W * 0.96, y: i < 2 ? W * 0.04 : H - W * 0.04)
                }
            }
            if s.lyrics { LyricLine(W: W, st: st).position(x: W / 2, y: c.y + R + W * 0.05 + info - W * 0.03 + lyr / 2) }
        }
        .frame(width: W, height: H)
        .coordinateSpace(name: "deck")
        .onHover { h in withAnimation(.easeOut(duration: 0.2)) { hover = h } }
        .onChange(of: music.title) { _, _ in
            swapping = true; Spin.shared.hold = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { Spin.shared.hold = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { swapping = false }
        }
        .contextMenu { if !preview { menu } }
        .preferredColorScheme(st.text == Zest.ink ? .light : .dark)
    }

    // MARK: deck

    @ViewBuilder private func plinth(_ st: DeckStyle, tint: Color, W: CGFloat, H: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: W * 0.07, style: .continuous)
        ZStack {
            if st.isGlass {
                BlurBehind(radius: W * 0.07)
                if let t = Color(hex: s.glassTint) { shape.fill(t.opacity(s.glassAlpha)) }
            }
            shape.fill(LinearGradient(colors: [st.top, st.bottom], startPoint: .top, endPoint: .bottom))
            if st.isWood { WoodGrain().clipShape(shape) }
            if s.matchAlbum { shape.fill(LinearGradient(colors: [tint.opacity(0.28), .clear, tint.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)).blendMode(.overlay) }
            if s.grain && !st.isGlass { Grain().clipShape(shape).opacity(0.5) }
            shape.strokeBorder(LinearGradient(colors: [st.trim.opacity(0.9), st.trim.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
            shape.inset(by: 5).strokeBorder(.white.opacity(st.isGlass ? 0.35 : 0.06), lineWidth: 1)
            if !st.isGlass {
                RoundedRectangle(cornerRadius: W * 0.05, style: .continuous).inset(by: W * 0.022)
                    .strokeBorder(LinearGradient(colors: [.black.opacity(0.45), st.trim.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
                LinearGradient(colors: [.white.opacity(0.13), .clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom).clipShape(shape).allowsHitTesting(false)
            }
        }
        .frame(width: W, height: H)
        .contentShape(shape)
        .gesture(DragGesture(minimumDistance: 1).onChanged { _ in if !preview { WidgetController.shared?.drag(false) } }.onEnded { _ in if !preview { WidgetController.shared?.drag(true) } })
        .shadow(color: .black.opacity(st.isGlass ? 0 : 0.45), radius: 18, y: 10)
        .shadow(color: tint.opacity(music.isPlaying && !st.isGlass ? 0.35 : 0), radius: 30)
    }

    // MARK: tonearm

    private func needleAngle(_ P: CGPoint, _ L: CGFloat, _ c: CGPoint, radius: CGFloat) -> Double {
        var best = 0.0, err = CGFloat.greatestFiniteMagnitude
        var a = 0.0
        while a < 70 {
            let t = a * .pi / 180
            let n = CGPoint(x: P.x - L * sin(t), y: P.y + L * cos(t))
            let e = abs(hypot(n.x - c.x, n.y - c.y) - radius)
            if e < err { err = e; best = a }
            a += 0.25
        }
        return best
    }

    @ViewBuilder private func tonearm(P: CGPoint, L: CGFloat, c: CGPoint, R: CGFloat, W: CGFloat, st: DeckStyle, tint: Color) -> some View {
        let outer = needleAngle(P, L, c, radius: R * 0.93), inner = needleAngle(P, L, c, radius: R * 0.42)
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let prog = music.duration > 0 ? music.elapsed(at: tl.date) / music.duration : 0
            let playAngle = outer + (inner - outer) * min(1, max(0, prog))
            let target = dragAngle ?? (music.isPlaying && !swapping ? playAngle : -4)
            ZStack(alignment: .topLeading) {
                // base
                Circle().fill(RadialGradient(colors: [Metal.colors(s.arm)[0], Metal.colors(s.arm)[1]], center: .topLeading, startRadius: 1, endRadius: R * 0.3))
                    .overlay(Circle().strokeBorder(st.trim.opacity(0.8), lineWidth: 1.2))
                    .frame(width: R * 0.36, height: R * 0.36).position(P).shadow(color: .black.opacity(0.45), radius: 4, y: 2)
                Arm(L: L, R: R, glow: music.isPlaying ? tint : .clear, metal: s.arm)
                    .frame(width: R * 0.4, height: L + R * 0.12)
                    .rotationEffect(.degrees(target), anchor: .top)
                    .position(x: P.x, y: P.y + (L + R * 0.12) / 2)
                    .shadow(color: .black.opacity(swapping ? 0.55 : 0.45), radius: swapping ? 10 : 4, x: 3, y: swapping ? 12 : 4)
                    .animation(.spring(response: 0.7, dampingFraction: 0.72), value: target)
                Circle().fill(Color(white: 0.2)).frame(width: R * 0.1, height: R * 0.1).position(P)
            }
        }
    }

    // MARK: record gesture

    private func discGesture(_ c: CGPoint) -> some Gesture {
        func ang(_ p: CGPoint) -> Double { atan2(p.y - c.y, p.x - c.x) * 180 / .pi }
        return DragGesture(minimumDistance: 0, coordinateSpace: .named("deck"))
            .onChanged { v in
                let sp = Spin.shared
                if !sp.scrubbing {
                    guard hypot(v.translation.width, v.translation.height) > 5 else { return }
                    sp.scrubBase = music.elapsed(); sp.scrubbing = true; lastA = ang(v.startLocation)
                }
                let a = ang(v.location)
                var d = a - (lastA ?? a)
                if d > 180 { d -= 360 } else if d < -180 { d += 360 }
                lastA = a
                sp.scrub = max(-380, min(380, sp.scrub + d))
            }
            .onEnded { _ in
                let sp = Spin.shared
                lastA = nil
                guard sp.scrubbing else {             // a click on the record
                    music.isPlaying ? music.togglePlay() : music.playOrStart(); return
                }
                let deg = sp.scrub, base = sp.scrubBase
                withAnimation(.spring(response: 0.5)) { sp.endScrub() }
                guard music.hasMedia else { return }
                if deg >= 345 { music.next() }                       // a full turn forward: song finished
                else if deg <= -345 { music.seek(to: 0) }            // a full turn back: from the beginning
                else if abs(deg) > 6 { music.seek(to: music.scrubTarget(base: base, deg: deg)) }
            }
    }

    @ViewBuilder private var menu: some View {
        Button(music.isPlaying ? "Pause" : "Play") { music.isPlaying ? music.togglePlay() : music.playOrStart() }
        Button("Next Track") { music.next() }
        Button("Previous Track") { music.previous() }
        Divider()
        Button("Open Record Crate…") { CrateWindow.show() }
        Button(s.lyrics ? "Hide Lyrics" : "Show Lyrics") { s.lyrics.toggle() }
        Button(s.locked ? "Unlock Position" : "Lock Position") { s.locked.toggle() }
        Button(s.level == "float" ? "Put on Desktop" : "Float Above Windows") { s.level = s.level == "float" ? "desktop" : "float" }
        Divider()
        Button("Preferences…") { AppDelegate.shared?.showPrefs(tab: 0) }
        Button("Check for Updates…") { Updater.shared.check(userInitiated: true) }
        Button("About Zestspin") { AppDelegate.shared?.showPrefs(tab: 3) }
        Divider()
        Button("Hide Turntable") { WidgetController.shared?.hide() }
        Button("Quit Zestspin") { NSApp.terminate(nil) }
    }

    // MARK: info

    @ViewBuilder private func infoStrip(_ st: DeckStyle, W: CGFloat, y: CGFloat, tint: Color) -> some View {
        HStack(spacing: W * 0.035) {
            Circle().fill(music.isPlaying ? tint : st.sub.opacity(0.3)).frame(width: W * 0.022, height: W * 0.022)
                .shadow(color: music.isPlaying ? tint : .clear, radius: 5)
            VStack(alignment: .leading, spacing: 1) {
                Text(music.hasMedia ? music.title : "Drop the needle to play")
                    .font(.system(size: W * 0.047, weight: .bold, design: .serif)).foregroundStyle(st.text).lineLimit(1)
                Text(music.hasMedia ? music.artist : "Apple Music · Spotify · JioSaavn")
                    .font(.system(size: W * 0.036, weight: .medium)).foregroundStyle(st.sub).lineLimit(1)
            }
            Spacer(minLength: 0)
            Knob(icon: "square.stack.fill", size: W * 0.085, st: st) { CrateWindow.show() }.help("Record Crate — pick an album")
            Knob(icon: "backward.fill", size: W * 0.085, st: st) { music.previous() }
            Knob(icon: "forward.fill", size: W * 0.085, st: st) { music.next() }
        }
        .padding(.horizontal, W * 0.07)
        .frame(width: W)
        .position(x: W / 2, y: y + W * 0.08)
    }
}

/// A polished, turned-metal hi-fi button — the same finish as the tonearm.
struct Knob: View {
    let icon: String, size: CGFloat, st: DeckStyle, action: () -> Void
    @ObservedObject var s = Settings.shared
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            MetalButtonFace(metal: s.knobMetal, icon: icon, size: size)
                .shadow(color: .black.opacity(0.5), radius: hover ? 4 : 2.5, y: 2.5)
                .scaleEffect(hover ? 1.06 : 1)
        }
        .buttonStyle(KnobPress())
        .onHover { h in withAnimation(.spring(response: 0.3)) { hover = h } }
    }
}

/// Turned metal: an outer collar lit like the tonearm tube, a domed cap lit the other way, an engraved symbol.
struct MetalButtonFace: View {
    let metal: String, icon: String, size: CGFloat
    var body: some View {
        let c = Metal.colors(metal)
        ZStack {
            Circle().fill(LinearGradient(colors: [c[0], c[1], c[2], c[1]], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(AngularGradient(colors: [c[0], c[2], c[1], c[2], c[0], c[2], c[1], c[2], c[0]], center: .center))
                .padding(size * 0.13)
                .overlay(Circle().strokeBorder(.black.opacity(0.28), lineWidth: 0.7).padding(size * 0.13))
            Circle().fill(RadialGradient(colors: [.white.opacity(0.55), .clear], center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: size * 0.3))
                .padding(size * 0.13).blendMode(.screen)
            if !icon.isEmpty {
                Image(systemName: icon).font(.system(size: size * 0.3, weight: .heavy))
                    .foregroundStyle(Metal.ink(metal).opacity(0.82))
                    .shadow(color: .white.opacity(0.35), radius: 0, y: 0.7)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.black.opacity(0.42), lineWidth: 0.8))
    }
}

struct KnobPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Metal finishes for the tonearm, knobs, screws and nameplate.
enum Metal {
    static func colors(_ k: String) -> [Color] {
        switch k {
        case "brass": return [Color(red: 1, green: 0.93, blue: 0.66), Color(red: 0.7, green: 0.5, blue: 0.2), Color(red: 0.95, green: 0.8, blue: 0.45)]
        case "copper": return [Color(red: 1, green: 0.8, blue: 0.64), Color(red: 0.6, green: 0.3, blue: 0.16), Color(red: 0.9, green: 0.58, blue: 0.42)]
        case "black": return [Color(white: 0.45), Color(white: 0.07), Color(white: 0.26)]
        case "ivory": return [Color(red: 1, green: 0.99, blue: 0.93), Color(red: 0.8, green: 0.75, blue: 0.62), Color(red: 0.95, green: 0.92, blue: 0.83)]
        case "bakelite": return [Color(red: 0.55, green: 0.3, blue: 0.17), Color(red: 0.14, green: 0.06, blue: 0.03), Color(red: 0.34, green: 0.17, blue: 0.09)]
        case "jade": return [Color(red: 0.66, green: 0.93, blue: 0.76), Color(red: 0.08, green: 0.4, blue: 0.28), Color(red: 0.35, green: 0.7, blue: 0.5)]
        case "red": return [Color(red: 1, green: 0.6, blue: 0.56), Color(red: 0.55, green: 0.05, blue: 0.06), Color(red: 0.88, green: 0.2, blue: 0.18)]
        case "gold": return [Color(red: 1, green: 0.97, blue: 0.72), Color(red: 0.78, green: 0.58, blue: 0.08), Color(red: 1, green: 0.84, blue: 0.3)]
        case "silver": return [Color(red: 0.95, green: 0.97, blue: 1), Color(red: 0.6, green: 0.63, blue: 0.68), Color(red: 0.82, green: 0.85, blue: 0.9)]
        case "white": return [Color(white: 1), Color(white: 0.8), Color(white: 0.94)]
        case "lemon": return [Color(red: 1, green: 0.98, blue: 0.62), Color(red: 0.62, green: 0.68, blue: 0.08), Color(red: 0.85, green: 0.95, blue: 0.3)]
        default: return [Color(white: 0.98), Color(white: 0.52), Color(white: 0.85)]   // chrome
        }
    }
    static func linear(_ k: String, _ a: UnitPoint = .leading, _ b: UnitPoint = .trailing) -> LinearGradient {
        let c = colors(k); return LinearGradient(colors: [c[0], c[1], c[2], c[1]], startPoint: a, endPoint: b)
    }
    static func ink(_ k: String) -> Color { ["black", "bakelite", "copper", "jade", "red"].contains(k) ? Color(white: 0.94) : Color(white: 0.1) }
}

struct Screw: View {
    let d: CGFloat, metal: String, turn: Double
    var body: some View {
        let c = Metal.colors(metal)
        Circle().fill(RadialGradient(colors: [c[0], c[1]], center: UnitPoint(x: 0.3, y: 0.3), startRadius: 0, endRadius: d * 0.7))
            .overlay(Rectangle().fill(.black.opacity(0.55)).frame(width: d * 0.75, height: max(1, d * 0.14)).rotationEffect(.degrees(turn)))
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 0.6))
            .frame(width: d, height: d)
            .shadow(color: .black.opacity(0.5), radius: 0.8, y: 0.8)
            .allowsHitTesting(false)
    }
}

struct Nameplate: View {
    let W: CGFloat, metal: String
    var body: some View {
        let ink = Metal.ink(metal)
        HStack(spacing: W * 0.02) {
            Circle().fill(.black.opacity(0.4)).frame(width: W * 0.009, height: W * 0.009)
            Text("ZESTSPIN").font(.system(size: W * 0.024, weight: .bold, design: .serif)).kerning(W * 0.006)
            Text("·").font(.system(size: W * 0.024, weight: .bold))
            Text("HIGH FIDELITY").font(.system(size: W * 0.018, weight: .semibold, design: .serif)).kerning(W * 0.004)
            Circle().fill(.black.opacity(0.4)).frame(width: W * 0.009, height: W * 0.009)
        }
        .foregroundStyle(ink.opacity(0.8))
        .shadow(color: .white.opacity(0.3), radius: 0, y: 0.6)
        .padding(.horizontal, W * 0.03).padding(.vertical, W * 0.009)
        .background(RoundedRectangle(cornerRadius: W * 0.008).fill(Metal.linear(metal, .top, .bottom)))
        .overlay(RoundedRectangle(cornerRadius: W * 0.008).strokeBorder(.black.opacity(0.35), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
        .allowsHitTesting(false)
    }
}

/// Strobe dots around the platter rim, like a classic direct-drive deck.
struct Strobe: View {
    var body: some View {
        Canvas { ctx, sz in
            let r = sz.width / 2, ce = CGPoint(x: r, y: r)
            for i in 0..<90 {
                let a = Double(i) / 90 * 2 * .pi
                let p = CGPoint(x: ce.x + cos(a) * (r - 2.2), y: ce.y + sin(a) * (r - 2.2))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 0.8, y: p.y - 0.8, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.32)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The record lifting off the platter, sliding away, and the next one sliding on and settling down.
struct RecordLift: ViewModifier {
    let x: CGFloat, lift: CGFloat, d: CGFloat
    func body(content: Content) -> some View {
        content
            .scaleEffect(1 + 0.07 * lift)
            .offset(x: x * d, y: -lift * d * 0.04)
            .shadow(color: .black.opacity(0.2 + 0.4 * lift), radius: 3 + 16 * lift, y: 2 + 14 * lift)
    }
}

extension AnyTransition {
    static func record(_ d: CGFloat) -> AnyTransition {
        .asymmetric(
            insertion: AnyTransition.modifier(active: RecordLift(x: -0.9, lift: 1, d: d), identity: RecordLift(x: 0, lift: 0, d: d))
                .combined(with: .opacity)
                .animation(.spring(response: 0.7, dampingFraction: 0.74).delay(0.42)),
            removal: AnyTransition.modifier(active: RecordLift(x: 0.9, lift: 1, d: d), identity: RecordLift(x: 0, lift: 0, d: d))
                .combined(with: .opacity)
                .animation(.easeIn(duration: 0.5).delay(0.12)))
    }
}

struct Arm: View {
    let L: CGFloat, R: CGFloat, glow: Color
    var metal = "chrome"
    var body: some View {
        let w = R * 0.4, tube = max(2.5, R * 0.035)
        ZStack(alignment: .top) {
            // counterweight stub above the pivot is part of the base; the tube runs down to the headshell
            Capsule().fill(Metal.linear(metal))
                .frame(width: tube, height: L * 0.86).offset(y: 0)
            // headshell, angled like a real S-arm
            ZStack {
                RoundedRectangle(cornerRadius: R * 0.03).fill(Metal.linear(metal, .top, .bottom))
                    .frame(width: R * 0.16, height: R * 0.28)
                RoundedRectangle(cornerRadius: R * 0.02).fill(Color(white: 0.12)).frame(width: R * 0.11, height: R * 0.1).offset(y: R * 0.08)
                Circle().fill(glow).frame(width: R * 0.04, height: R * 0.04).offset(y: R * 0.14).shadow(color: glow, radius: 6)
            }
            .rotationEffect(.degrees(22))
            .offset(x: -R * 0.03, y: L * 0.84)
        }
        .frame(width: w, height: L + R * 0.12, alignment: .top)
    }
}

struct SpinningDisc: View {
    let d: CGFloat, vinyl: String, art: NSImage?, tint: Color, title: String
    @ObservedObject var spin = Spin.shared
    var body: some View {
        Disc(d: d, vinyl: vinyl, art: art, tint: tint)
            .drawingGroup()
            .rotationEffect(.degrees(spin.angle))
            .rotationEffect(.degrees(spin.scrub))
            .frame(width: d, height: d)
            .id(title + vinyl)
            .transition(.record(d))
    }
}

struct Disc: View {
    let d: CGFloat, vinyl: String, art: NSImage?, tint: Color
    var body: some View {
        ZStack {
            base
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                var r = size.width / 2 - 2, i = 0
                let inner = size.width * 0.2
                while r > inner {
                    let gap = i % 34 == 33
                    let a: Double = gap ? 0.02 : (i % 5 == 0 ? 0.16 : 0.07)
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(a)), lineWidth: gap ? 1.4 : 0.55)
                    r -= max(1.1, size.width / 260); i += 1
                }
            }
            .blendMode(.screen)
            label.frame(width: d * 0.36, height: d * 0.36).clipShape(Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1))
            Circle().fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: d * 0.035, height: d * 0.035)
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
    }

    @ViewBuilder private var base: some View {
        switch vinyl {
        case "picture":
            if let art { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).overlay(Color.black.opacity(0.15)) }
            else { Circle().fill(RadialGradient(colors: [Color(white: 0.14), Color(white: 0.02)], center: .center, startRadius: 0, endRadius: d / 2)) }
        case "album":
            Circle().fill(RadialGradient(colors: [tint.opacity(0.85), tint.opacity(0.55), Color.black.opacity(0.85)], center: .center, startRadius: d * 0.1, endRadius: d / 2))
                .background(Circle().fill(.black))
        case "lemon":
            Circle().fill(RadialGradient(colors: [Zest.lemon.opacity(0.9), Color(red: 0.95, green: 0.7, blue: 0.05)], center: .center, startRadius: 0, endRadius: d / 2))
        default:
            Circle().fill(RadialGradient(colors: [Color(white: 0.13), Color(white: 0.02)], center: .center, startRadius: 0, endRadius: d / 2))
        }
    }

    @ViewBuilder private var label: some View {
        if let art { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill) }
        else {
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.96, blue: 0.6), Zest.lemon], center: .center, startRadius: 0, endRadius: d * 0.18))
                ForEach(0..<8) { i in
                    Rectangle().fill(.white.opacity(0.7)).frame(width: 1.5, height: d * 0.16).offset(y: -d * 0.08).rotationEffect(.degrees(Double(i) * 45))
                }
                Text("ZESTSPIN").font(.system(size: d * 0.028, weight: .heavy, design: .rounded)).foregroundStyle(Zest.ink.opacity(0.75)).offset(y: d * 0.1)
            }
        }
    }
}

struct WoodGrain: View {
    var body: some View {
        Canvas { ctx, size in
            for i in 0..<38 {
                let y0 = CGFloat(i) / 38 * size.height
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y0))
                var x: CGFloat = 0
                while x <= size.width {
                    let y = y0 + sin(x / 37 + CGFloat(i) * 1.7) * 3 + sin(x / 11 + CGFloat(i)) * 0.8
                    p.addLine(to: CGPoint(x: x, y: y)); x += 6
                }
                ctx.stroke(p, with: .color(.black.opacity(i % 3 == 0 ? 0.14 : 0.06)), lineWidth: i % 5 == 0 ? 1.6 : 0.8)
            }
        }
        .blendMode(.multiply)
    }
}

struct Grain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x5EED
            func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
            for _ in 0..<Int(size.width * size.height / 60) {
                let x = CGFloat(next()) * size.width, y = CGFloat(next()) * size.height
                ctx.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.white.opacity(0.02 + next() * 0.06)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Shows where the song will land while you turn the record by hand.
struct ScrubBadge: View {
    let W: CGFloat
    @ObservedObject var spin = Spin.shared
    @ObservedObject var music = MusicModel.shared
    var body: some View {
        if spin.scrubbing && music.hasMedia {
            let deg = spin.scrub
            let label = deg >= 345 ? "Next song ⏭" : deg <= -345 ? "⏮ From the start" : Self.time(music.scrubTarget(base: spin.scrubBase, deg: deg))
            Text(label)
                .font(.system(size: W * 0.045, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, W * 0.03).padding(.vertical, W * 0.012)
                .background(Capsule().fill(.black.opacity(0.65)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
                .transition(.scale.combined(with: .opacity))
        }
    }
    static func time(_ t: Double) -> String { let s = Int(max(0, t)); return String(format: "%d:%02d", s / 60, s % 60) }
}

/// The current line of synced lyrics, rolling up as the song plays.
struct LyricLine: View {
    let W: CGFloat, st: DeckStyle
    @ObservedObject var music = MusicModel.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { tl in
            let line = music.currentLyric(at: tl.date) ?? (music.hasMedia ? (music.lyrics.isEmpty ? "♪  no synced lyrics for this song" : "♪") : "♪")
            ZStack {
                Text(line)
                    .font(.system(size: W * 0.042, weight: .semibold, design: .rounded))
                    .foregroundStyle(st.text.opacity(line.hasPrefix("♪") ? 0.55 : 0.95))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .id(line)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
            }
            .frame(width: W * 0.86, height: W * 0.075)
            .clipped()
            .animation(.easeOut(duration: 0.35), value: line)
        }
    }
}

/// Real see-through blur of whatever is behind the widget (wallpaper, other widgets), like macOS widgets.
struct BlurBehind: NSViewRepresentable {
    var radius: CGFloat
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active
        v.appearance = NSAppearance(named: .vibrantDark)
        v.maskImage = Self.mask(radius)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.maskImage = Self.mask(radius) }
    static func mask(_ r: CGFloat) -> NSImage {
        let side = r * 2 + 2
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill(); NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill(); return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }
}
