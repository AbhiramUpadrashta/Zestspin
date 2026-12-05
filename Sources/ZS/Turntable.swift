//
//  Turntable.swift — Zestspin
//  The vintage turntable: spinning record (album art label or picture disc), a tonearm you drop on the
//  record to play and lift to pause, album-coloured light, and a wood / black / pearl / glass deck.
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import SwiftUI
import AppKit

/// Turns the record with a little inertia: it spins up when music plays and coasts to a stop on pause.
@MainActor
final class Spin: ObservableObject {
    static let shared = Spin()
    @Published var angle: Double = 0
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
        let target = MusicModel.shared.isPlaying ? Double(Settings.shared.rpm) * 6 : 0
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
        case "glass": return DeckStyle(top: .white.opacity(0.28), bottom: .white.opacity(0.08), trim: .white.opacity(0.7), text: .white, sub: .white.opacity(0.75), isGlass: true, isWood: false)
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

    var body: some View {
        let W = s.width
        let st = DeckStyle.of(s.deck)
        let D = W * 0.64, R = D / 2
        let c = CGPoint(x: W * 0.41, y: W * 0.06 + R + W * 0.03)
        let P = CGPoint(x: c.x + R * 1.13, y: c.y - R * 0.86)
        let L = R * 1.62
        let info: CGFloat = s.showInfo ? W * 0.2 : W * 0.06
        let H = c.y + R + W * 0.05 + info
        let tint = s.matchAlbum ? music.artworkColor : Zest.lime

        ZStack(alignment: .topLeading) {
            plinth(st, tint: tint, W: W, H: H)
            // platter + glow
            Circle().fill(RadialGradient(colors: [tint.opacity(music.isPlaying ? 0.55 : 0.12), .clear], center: .center, startRadius: R * 0.6, endRadius: R * 1.35))
                .frame(width: R * 2.7, height: R * 2.7).position(c).blur(radius: 6).animation(.easeInOut(duration: 1.2), value: music.isPlaying)
            Circle().fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                .frame(width: D * 1.05, height: D * 1.05).position(c)
                .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
            SpinningDisc(d: D, vinyl: s.vinyl, art: music.artwork, tint: tint, title: music.title).position(c)
            // static light reflection on the record
            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.16), .clear, .clear, .white.opacity(0.1), .clear], center: .center))
                .frame(width: D, height: D).position(c).blendMode(.screen).allowsHitTesting(false)
            // 33 / 45 badge
            Text("\(s.rpm)").font(.system(size: W * 0.032, weight: .heavy, design: .rounded)).foregroundStyle(st.sub)
                .padding(.horizontal, W * 0.018).padding(.vertical, W * 0.006)
                .background(Capsule().stroke(st.sub.opacity(0.6), lineWidth: 1))
                .position(x: W * 0.09, y: W * 0.07)
                .onTapGesture { withAnimation { s.rpm = s.rpm == 33 ? 45 : 33 } }
            tonearm(P: P, L: L, c: c, R: R, W: W, st: st, tint: tint)
            if s.showInfo { infoStrip(st, W: W, y: c.y + R + W * 0.05, tint: tint) }
        }
        .frame(width: W, height: H)
        .coordinateSpace(name: "deck")
        .onHover { hover = $0 }
        .preferredColorScheme(st.text == Zest.ink ? .light : .dark)
    }

    // MARK: deck

    @ViewBuilder private func plinth(_ st: DeckStyle, tint: Color, W: CGFloat, H: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: W * 0.07, style: .continuous)
        ZStack {
            if st.isGlass { shape.fill(.ultraThinMaterial) }
            shape.fill(LinearGradient(colors: [st.top, st.bottom], startPoint: .top, endPoint: .bottom))
            if st.isWood { WoodGrain().clipShape(shape) }
            if s.matchAlbum { shape.fill(LinearGradient(colors: [tint.opacity(0.28), .clear, tint.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)).blendMode(.overlay) }
            if s.grain { Grain().clipShape(shape).opacity(0.5) }
            shape.strokeBorder(LinearGradient(colors: [st.trim.opacity(0.9), st.trim.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
            shape.inset(by: 5).strokeBorder(.white.opacity(st.isGlass ? 0.35 : 0.06), lineWidth: 1)
        }
        .frame(width: W, height: H)
        .contentShape(shape)
        .gesture(DragGesture(minimumDistance: 1).onChanged { _ in if !preview { WidgetController.shared?.drag(false) } }.onEnded { _ in if !preview { WidgetController.shared?.drag(true) } })
        .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
        .shadow(color: tint.opacity(music.isPlaying ? 0.35 : 0), radius: 30)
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
            let target = dragAngle ?? (music.isPlaying ? playAngle : -4)
            ZStack(alignment: .topLeading) {
                // base
                Circle().fill(RadialGradient(colors: [Color(white: 0.85), Color(white: 0.35)], center: .topLeading, startRadius: 1, endRadius: R * 0.3))
                    .overlay(Circle().strokeBorder(st.trim.opacity(0.8), lineWidth: 1.2))
                    .frame(width: R * 0.36, height: R * 0.36).position(P).shadow(color: .black.opacity(0.45), radius: 4, y: 2)
                Arm(L: L, R: R, glow: music.isPlaying ? tint : .clear)
                    .frame(width: R * 0.4, height: L + R * 0.12)
                    .rotationEffect(.degrees(target), anchor: .top)
                    .position(x: P.x, y: P.y + (L + R * 0.12) / 2)
                    .shadow(color: .black.opacity(dragAngle == nil ? 0.45 : 0.6), radius: dragAngle == nil ? 4 : 9, x: 3, y: dragAngle == nil ? 4 : 10)
                    .animation(.spring(response: 0.7, dampingFraction: 0.72), value: target)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("deck"))
                        .onChanged { v in
                            let a = atan2(-(v.location.x - P.x), v.location.y - P.y) * 180 / .pi
                            dragAngle = min(inner + 4, max(-6, a))
                        }
                        .onEnded { _ in
                            let a = dragAngle ?? 0
                            dragAngle = nil
                            if a > outer * 0.55 { if !music.isPlaying { music.playOrStart() } }
                            else if music.isPlaying { music.togglePlay() }
                        })
                    .onTapGesture { music.isPlaying ? music.togglePlay() : music.playOrStart() }
                    .help(music.isPlaying ? "Lift the arm to pause" : "Drop the arm on the record to play")
                Circle().fill(Color(white: 0.2)).frame(width: R * 0.1, height: R * 0.1).position(P)
            }
        }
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

struct Knob: View {
    let icon: String, size: CGFloat, st: DeckStyle, action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(st.text.opacity(hover ? 1 : 0.8))
                .frame(width: size, height: size)
                .background(Circle().fill(LinearGradient(colors: [st.trim.opacity(0.55), st.trim.opacity(0.15)], startPoint: .top, endPoint: .bottom)))
                .overlay(Circle().strokeBorder(st.trim.opacity(0.7), lineWidth: 1))
                .scaleEffect(hover ? 1.08 : 1)
        }
        .buttonStyle(.plain).onHover { h in withAnimation(.spring(response: 0.3)) { hover = h } }
    }
}

struct Arm: View {
    let L: CGFloat, R: CGFloat, glow: Color
    var body: some View {
        let w = R * 0.4, tube = max(2.5, R * 0.035)
        ZStack(alignment: .top) {
            // counterweight stub above the pivot is part of the base; the tube runs down to the headshell
            Capsule().fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.55), Color(white: 0.85)], startPoint: .leading, endPoint: .trailing))
                .frame(width: tube, height: L * 0.86).offset(y: 0)
            // headshell, angled like a real S-arm
            ZStack {
                RoundedRectangle(cornerRadius: R * 0.03).fill(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.5)], startPoint: .top, endPoint: .bottom))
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
            .frame(width: d, height: d)
            .id(title + vinyl)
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
