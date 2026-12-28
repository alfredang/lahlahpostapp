import SwiftUI

/// The sign-in screen's hero: the paper plane delivers a video, then a social post,
/// and each network shows it its own way. Every frame is worked out from the time
/// alone, so it can be paused, or held still for people who turn motion off.
struct HeroStage: View {
    @Binding var mode: Mode
    /// Something else has the person's attention, such as the keyboard.
    var paused = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @State private var began = Date.now
    /// Set once the person picks a tab: the two then stop taking turns.
    @State private var chosen = false

    private static let turn = 7.0
    private static let settled = 4.0
    static let size = CGSize(width: 354, height: 262)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 24) {
                tab("A video", .video)
                tab("A social post", .social)
                Spacer(minLength: 0)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
            stage
        }
        .task(id: Turn(mode: mode, stop: paused || chosen || still || scene != .active)) {
            guard !(paused || chosen || still || scene != .active) else { return }
            began = .now
            try? await Task.sleep(for: .seconds(Self.turn))
            guard !Task.isCancelled else { return }
            began = .now
            mode = mode == .video ? .social : .video
        }
    }

    private struct Turn: Equatable { let mode: Mode, stop: Bool }
    private var still: Bool { reduceMotion || voiceOver }

    private func tab(_ title: String, _ value: Mode) -> some View {
        Button {
            chosen = true
            began = .now
            mode = value
        } label: {
            Text(title)
                .font(.headline)
                .foregroundStyle(mode == value ? Color.primary : Theme.muted)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { Rectangle().fill(mode == value ? Theme.ember : .clear).frame(height: 3) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == value ? .isSelected : [])
    }

    private var stage: some View {
        TimelineView(.animation(paused: paused || reduceMotion)) { timeline in
            let t = reduceMotion ? Self.settled : max(0, timeline.date.timeIntervalSince(began))
            Scene(mode: mode, t: t, leaves: !(chosen || still || paused) ? Self.turn - 0.45 : .infinity)
        }
        .modifier(FitWidth(size: Self.size))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode == .video
            ? "Illustration of one video posted to YouTube, Instagram and TikTok"
            : "Illustration of one post shared on LinkedIn, Instagram and Facebook")
    }
}

/// Draws at one size and scales to the width it is given, so nothing reflows on iPad.
private struct FitWidth: ViewModifier {
    let size: CGSize
    func body(content: Content) -> some View {
        Color.clear
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    content
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(g.size.width / size.width, anchor: .topLeading)
                }
            }
    }
}

// MARK: - One frame

private struct Scene: View {
    let mode: Mode
    let t: Double
    let leaves: Double

    /// Where the plane waits. The cards leave this corner free.
    private static let home = CGPoint(x: 44, y: 212)
    private static let flight = 1.5

    var body: some View {
        ZStack(alignment: .topLeading) {
            if mode == .video {
                card(0, x: 0, y: 0, w: 222, h: 153, tilt: -5) {
                    Heading(network: .youtube, name: "Build your first app", posted: posted(0))
                    Clip(t: t, wide: true)
                        .overlay(alignment: .bottomLeading) {
                            Rectangle().fill(.black.opacity(0.25)).frame(height: 4)
                                .overlay(alignment: .leading) { Rectangle().fill(Color(red: 1, green: 0, blue: 0)).frame(width: 206 * (t / 7).truncatingRemainder(dividingBy: 1)) }
                        }
                        .clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
                card(1, x: 98, y: 127, w: 124, h: 135, tilt: 6) {
                    Heading(network: .instagram, name: "", posted: posted(1))
                    Clip(t: t, caption: 0.86).clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
                phone(2, x: 234, y: 0, w: 120, h: 262)
            } else {
                card(0, x: 0, y: 0, w: 188, h: 118, tilt: -5) {
                    Heading(network: .linkedin, name: "Clay Corner", posted: posted(0))
                    Text("Eight places. One weekend. Your first bowl. \(Text("#pottery").foregroundStyle(Color.accentColor))")
                        .font(.system(size: 14.5)).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                card(1, x: 88, y: 104, w: 110, h: 158, tilt: 6) {
                    Heading(network: .instagram, name: "", posted: posted(1))
                    Bowl(t: t).clipShape(.rect(cornerRadius: 10, style: .continuous))
                    Text("Your first bowl").font(.system(size: 11.5, weight: .medium))
                }
                card(2, x: 208, y: 0, w: 146, h: 262, tilt: 7) {
                    Heading(network: .facebook, name: "", posted: posted(2))
                    Text("Never touched clay before? Join our beginners' weekend.")
                        .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                    Bowl(t: t).clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
            }
            trail
            plane
        }
        .frame(width: HeroStage.size.width, height: HeroStage.size.height, alignment: .topLeading)
    }

    // MARK: Cards

    private func lands(_ i: Int) -> Double { 0.35 + Double(i) * 0.28 }
    /// How far "Posted" has appeared, from 0 to 1.
    private func posted(_ i: Int) -> Double { ((t - lands(i) - 0.75) / 0.25).unit }

    private func place<V: View>(_ i: Int, x: Double, y: Double, w: Double, h: Double, tilt: Double, _ content: V) -> some View {
        let p = ((t - lands(i)) / 0.6).unit
        let away = 1 - overshoot(p)
        let gone = ((t - leaves) / 0.35).unit
        let bob = p < 1 ? 0 : sin(t * 1.3 + Double(i) * 2) * 1.6
        // Each card starts from the plane's corner and settles with a small overshoot.
        let dx = (Self.home.x - (x + w / 2)) * 0.55, dy = (Self.home.y - (y + h / 2)) * 0.55
        return content
            .frame(width: w, height: h)
            .rotationEffect(.degrees(away * tilt * 2))
            .scaleEffect(1 - 0.35 * away)
            .offset(x: x + dx * away, y: y + dy * away + bob + gone * 14)
            .opacity((p * 4).unit * (1 - gone))
    }

    private func card(_ i: Int, x: Double, y: Double, w: Double, h: Double, tilt: Double, @ViewBuilder _ content: () -> some View) -> some View {
        place(i, x: x, y: y, w: w, h: h, tilt: tilt,
              VStack(alignment: .leading, spacing: 6, content: content)
                .padding(8)
                .frame(width: w, height: h, alignment: .topLeading)
                .background(Theme.card, in: .rect(cornerRadius: 16, style: .continuous))
                .shadow(color: Color(red: 0.36, green: 0.15, blue: 0.07).opacity(0.22), radius: 10, y: 7))
    }

    private func phone(_ i: Int, x: Double, y: Double, w: Double, h: Double) -> some View {
        place(i, x: x, y: y, w: w, h: h, tilt: 7,
              Clip(t: t)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("@yourcompany").font(.system(size: 11, weight: .bold))
                        Posted(shown: posted(i), color: Theme.successOnDark)
                    }
                    .lineLimit(1).foregroundStyle(.white)
                    .padding(9).padding(.top, 26)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .center))
                }
                .overlay(alignment: .topLeading) { NetworkIcon(platform: "tiktok", size: 20).padding(9).environment(\.colorScheme, .light) }
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .padding(5)
                .background(Theme.onEmber, in: .rect(cornerRadius: 23, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(.white.opacity(0.14)) }
                .shadow(color: Color(red: 0.36, green: 0.15, blue: 0.07).opacity(0.3), radius: 12, y: 8))
    }

    // MARK: The plane

    /// A loop out over the cards and back to its corner.
    private static let route = Path { p in
        p.move(to: home)
        p.addCurve(to: CGPoint(x: 250, y: 40), control1: CGPoint(x: 90, y: 120), control2: CGPoint(x: 160, y: 20))
        p.addCurve(to: home, control1: CGPoint(x: 400, y: 70), control2: CGPoint(x: 190, y: 300))
    }
    /// How far round the loop, eased at both ends.
    private var flown: Double { let p = (t / Self.flight).unit; return p * p * (3 - 2 * p) }

    private var plane: some View {
        let p = flown, flying = p > 0 && p < 1
        let at = p <= 0 || p >= 1 ? Self.home : point(p)
        let next = point(min(1, p + 0.01)), last = point(max(0, p - 0.01))
        // The drawing points up and to the right already.
        let heading = atan2(next.y - last.y, next.x - last.x) * 180 / .pi + 45
        let rest = sin(t * 2.2)
        // Turns back to its resting angle over the last stretch.
        let settle = ((p - 0.86) / 0.14).unit
        let wrapped = heading.remainder(dividingBy: 360)
        return PlaneMark(size: 50, outline: .primary)
            .rotationEffect(.degrees(flying ? wrapped * (1 - settle) : rest * 5))
            .offset(x: at.x - 25, y: at.y - 25 + (flying ? 0 : rest * 4))
            .shadow(color: .black.opacity(0.18), radius: 5, y: 5)
    }

    private var trail: some View {
        let p = flown
        return Self.route.trimmedPath(from: max(0, p - 0.3), to: max(0, p - 0.05))
            .stroke(Theme.ember, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 8]))
            .opacity(p >= 1 ? 0 : ((1 - p) * 5).unit)
    }

    private func point(_ p: Double) -> CGPoint { Self.route.trimmedPath(from: 0, to: max(0.0001, p)).currentPoint ?? Self.home }

    private func overshoot(_ p: Double) -> Double { let c = 1.5, q = p - 1; return 1 + (c + 1) * q * q * q + c * q * q }
}

private struct Heading: View {
    let network: Network
    let name: String
    let posted: Double
    var body: some View {
        HStack(spacing: 6) {
            NetworkIcon(platform: network.rawValue, size: 17)
            Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Posted(shown: posted, color: Theme.success)
        }
        .frame(height: 17)
    }
}

private struct Posted: View {
    let shown: Double
    let color: Color
    var body: some View {
        Text("✓ Posted").font(.system(size: 11.5, weight: .bold)).foregroundStyle(color).lineLimit(1).fixedSize()
            .scaleEffect(0.6 + 0.4 * shown, anchor: .trailing).opacity(shown)
    }
}

// MARK: - The drawings

/// The sample video. It fills its frame the way each network would crop it.
private struct Clip: View {
    let t: Double
    var wide = false
    /// How far down the caption sits, clear of the face.
    var caption = 0.7
    private static let words = ["Build", "your", "first", "app"]

    var body: some View {
        Canvas { g, size in
            let box = wide ? CGRect(x: -95, y: 116, width: 370, height: 208) : CGRect(x: 0, y: 0, width: 180, height: 320)
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hex: 0xFFD23F))
            g.fit(box, in: size)
            g.fill(Path(ellipseIn: CGRect(x: -6, y: 54, width: 192, height: 192)), with: .color(hex: 0xFF8A5B))
            g.fill(Path { p in
                p.move(to: .init(x: 30, y: 320))
                p.addCurve(to: .init(x: 90, y: 236), control1: .init(x: 30, y: 262), control2: .init(x: 56, y: 236))
                p.addCurve(to: .init(x: 150, y: 320), control1: .init(x: 124, y: 236), control2: .init(x: 150, y: 262))
            }, with: .color(hex: 0x5C2611))
            var head = g
            head.translateBy(x: 90, y: 236)
            head.rotate(by: .degrees(sin(t * 1.7) * 2.5))
            head.translateBy(x: -90, y: -236)
            head.fill(Path { p in
                p.move(to: .init(x: 78, y: 214)); p.addLine(to: .init(x: 102, y: 214)); p.addLine(to: .init(x: 102, y: 244))
                p.addCurve(to: .init(x: 78, y: 244), control1: .init(x: 102, y: 252), control2: .init(x: 78, y: 252))
            }, with: .color(hex: 0x9C5A3C))
            head.fill(Path(ellipseIn: CGRect(x: 58, y: 146, width: 64, height: 76)), with: .color(hex: 0xB86F4B))
            head.fill(Path { p in
                p.move(to: .init(x: 56, y: 184))
                p.addCurve(to: .init(x: 92, y: 126), control1: .init(x: 50, y: 138), control2: .init(x: 72, y: 126))
                p.addCurve(to: .init(x: 124, y: 184), control1: .init(x: 112, y: 126), control2: .init(x: 132, y: 140))
                p.addCurve(to: .init(x: 104, y: 152), control1: .init(x: 120, y: 166), control2: .init(x: 112, y: 156))
                p.addCurve(to: .init(x: 62, y: 158), control1: .init(x: 90, y: 160), control2: .init(x: 70, y: 160))
                p.addCurve(to: .init(x: 56, y: 184), control1: .init(x: 58, y: 164), control2: .init(x: 56, y: 172))
            }, with: .color(hex: 0x1D1A26))
            let open = t.truncatingRemainder(dividingBy: 2.8) > 2.65 ? 0.15 : 1.0
            for x in [78.0, 102.0] {
                head.fill(Path(ellipseIn: CGRect(x: x - 3.4, y: 186 - 3.4 * open, width: 6.8, height: 6.8 * open)), with: .color(hex: 0x1D1A26))
            }
            head.stroke(Path { p in
                p.move(to: .init(x: 80, y: 202))
                p.addCurve(to: .init(x: 100, y: 202), control1: .init(x: 86, y: 209), control2: .init(x: 94, y: 209))
            }, with: .color(hex: 0x1D1A26), style: .init(lineWidth: 3, lineCap: .round))
            g.fill(Path(roundedRect: CGRect(x: 40, y: 262, width: 100, height: 58), cornerRadius: 6), with: .color(hex: 0xE8EEF2))
            g.stroke(Path { p in
                p.move(to: .init(x: 80, y: 284)); p.addLine(to: .init(x: 70, y: 293)); p.addLine(to: .init(x: 80, y: 302))
                p.move(to: .init(x: 100, y: 284)); p.addLine(to: .init(x: 110, y: 293)); p.addLine(to: .init(x: 100, y: 302))
            }, with: .color(hex: 0x5C2611), style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
        .overlay(alignment: .bottom) {
            // The caption lights up word by word, like one burned into a real clip.
            GeometryReader { g in
                let lit = Int(t / 0.55) % 5
                HStack(spacing: 0) {
                    ForEach(Array(Self.words.enumerated()), id: \.offset) { i, word in
                        Text(word).padding(.horizontal, 2.5).padding(.vertical, 1.5)
                            .foregroundStyle(i == lit ? .white : Theme.onEmber)
                            .background(i == lit ? Theme.solid : .clear, in: .rect(cornerRadius: 3))
                    }
                }
                .font(.system(size: 9.5, weight: .bold)).lineLimit(1).fixedSize()
                .padding(2).background(.white, in: .rect(cornerRadius: 5))
                .position(x: g.size.width / 2, y: g.size.height * caption)
            }
        }
    }
}

/// The sample post's picture: a bowl turning on a potter's wheel.
private struct Bowl: View {
    let t: Double
    var body: some View {
        Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hex: 0xFBE6D9))
            g.fit(CGRect(x: 0, y: 0, width: 200, height: 200), in: size)
            g.fill(Path(ellipseIn: CGRect(x: 118, y: 26 + sin(t) * 3, width: 44, height: 44)), with: .color(hex: 0xFFD23F))
            g.fill(Path { p in
                p.move(to: .init(x: -200, y: 150)); p.addLine(to: .init(x: 0, y: 150))
                p.addCurve(to: .init(x: 200, y: 150), control1: .init(x: 40, y: 136), control2: .init(x: 160, y: 136))
                p.addLine(to: .init(x: 400, y: 150)); p.addLine(to: .init(x: 400, y: 400)); p.addLine(to: .init(x: -200, y: 400))
            }, with: .color(hex: 0x7C300E))
            g.fill(Path(ellipseIn: CGRect(x: 30, y: 137, width: 140, height: 30)), with: .color(hex: 0x5C2611))
            g.fill(Path(ellipseIn: CGRect(x: 38, y: 134, width: 124, height: 24)), with: .color(hex: 0xCFC9BB))
            let side = Path { p in
                p.move(to: .init(x: 46, y: 84))
                p.addCurve(to: .init(x: 100, y: 146), control1: .init(x: 48, y: 124), control2: .init(x: 72, y: 146))
                p.addCurve(to: .init(x: 154, y: 84), control1: .init(x: 128, y: 146), control2: .init(x: 152, y: 124))
            }
            g.fill(side, with: .color(hex: 0xE8743B))
            var inside = g
            inside.clip(to: side)
            inside.stroke(Path { p in
                p.move(to: .init(x: 40, y: 106))
                p.addCurve(to: .init(x: 160, y: 106), control1: .init(x: 80, y: 122), control2: .init(x: 120, y: 122))
            }, with: .color(hex: 0xB24A18), lineWidth: 13)
            // Dots in the band travel across the front, so the bowl turns.
            for k in 0..<8 {
                let a = t * 1.8 + Double(k) * .pi / 4
                guard cos(a) > 0 else { continue }
                let x = 100 + sin(a) * 50, w = 6 * cos(a)
                inside.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: 114.5 - pow(sin(a), 2) * 6, width: w, height: 6)), with: .color(hex: 0xFFD23F))
            }
            g.fill(Path(ellipseIn: CGRect(x: 46, y: 71, width: 108, height: 26)), with: .color(hex: 0xF3AE86))
            g.fill(Path(ellipseIn: CGRect(x: 56, y: 77, width: 88, height: 18)), with: .color(hex: 0x9E3D0F))
        }
    }
}

private extension GraphicsContext {
    /// Maps the drawing's box onto the frame, filling it and cropping what's over.
    mutating func fit(_ box: CGRect, in size: CGSize) {
        let s = max(size.width / box.width, size.height / box.height)
        translateBy(x: size.width / 2, y: size.height / 2)
        scaleBy(x: s, y: s)
        translateBy(x: -box.midX, y: -box.midY)
    }
}

private extension GraphicsContext.Shading {
    static func color(hex: Int) -> Self {
        .color(Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255))
    }
}

private extension Double {
    var unit: Double { Swift.min(1, Swift.max(0, self)) }
}

/// Warm light behind the hero, with the website's dotted paper.
struct HeroPaper: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.ember.opacity(scheme == .dark ? 0.2 : 0.26), .clear], center: .init(x: 0.85, y: 0.18), startRadius: 0, endRadius: 460)
            Canvas { g, size in
                var dots = Path()
                for x in stride(from: 11.0, to: size.width, by: 22) {
                    for y in stride(from: 11.0, to: size.height, by: 22) { dots.addEllipse(in: CGRect(x: x, y: y, width: 2, height: 2)) }
                }
                g.fill(dots, with: .color(Theme.ember.opacity(0.22)))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
