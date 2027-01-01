import SwiftUI

/// The black body that grows out of one side of the notch, with the flag riding out of it.
struct NotchHUDView: View {
    @ObservedObject var hud: NotchHUD
    let geometry: NotchGeometry

    /// Overshooting spring — the low damping is what gives the stretch its gooey feel.
    private var bodySpring: Animation { .spring(response: 0.42, dampingFraction: 0.62) }
    /// The flag settles a touch later than the body, so it reads as being pulled along by it.
    private var flagSpring: Animation { .spring(response: 0.46, dampingFraction: 0.66) }

    /// Opening settles without wobble, like something heavy; closing is quicker.
    private var openSpring: Animation {
        hud.isOpen
            ? .spring(response: 0.44, dampingFraction: 0.8)
            : .spring(response: 0.36, dampingFraction: 0.92)
    }

    private var bodySize: CGSize {
        hud.isOpen
            ? geometry.openSize
            : CGSize(width: geometry.notchWidth + wing, height: geometry.notchHeight)
    }

    private var tapeHeight: CGFloat { showsFlag ? geometry.tapeHeight : 0 }

    private var showsFlag: Bool { hud.isExpanded || hud.isOpen }

    /// Middle of the row below the notch, measured from where the flag is when closed.
    private var rowOffset: CGFloat {
        geometry.notchHeight / 2 + geometry.openRowHeight / 2 - 3
    }

    private var wing: CGFloat {
        guard hud.isExpanded else { return 0 }
        return geometry.wingWidth + (hud.activity == nil ? 0 : geometry.activityWidth)
    }

    /// Grow on one side only: the body widens while the opposite edge stays pinned to the
    /// real notch, so the cutout never appears to drift.
    private var bodyOffset: CGFloat {
        guard !hud.isOpen else { return 0 }
        return hud.side == .left ? -wing / 2 : wing / 2
    }

    private var flagOffset: CGFloat {
        // The same flag travels into the open panel, rather than one fading into another.
        if hud.isOpen { return -geometry.openSize.width / 2 + 38 }
        guard hud.isExpanded else { return 0 }
        let distance = geometry.notchWidth / 2 + geometry.wingWidth / 2
        return hud.side == .left ? -distance : distance
    }

    /// Beyond the flag, so the flag stays where it is when a dictation starts.
    private var activityOffset: CGFloat {
        let distance = geometry.notchWidth / 2 + geometry.wingWidth + geometry.activityWidth / 2 - 8
        return hud.side == .left ? -distance : distance
    }

    var body: some View {
        ZStack(alignment: .top) {
            NotchShape(
                topCornerRadius: hud.isOpen ? 10 : 6, bottomCornerRadius: hud.isOpen ? 24 : 13
            )
                .fill(.black)
                .overlay(alignment: .bottom) { tape }
                .clipShape(
                    NotchShape(
                        topCornerRadius: hud.isOpen ? 10 : 6,
                        bottomCornerRadius: hud.isOpen ? 24 : 13))
                .frame(width: bodySize.width, height: bodySize.height + tapeHeight)
                .shadow(color: .black.opacity(hud.isOpen ? 0.35 : 0), radius: 10, y: 4)
                .offset(x: bodyOffset)
                .animation(bodySpring, value: hud.isExpanded)
                .animation(bodySpring, value: hud.side)
                .animation(bodySpring, value: hud.activity == nil)
                .animation(openSpring, value: hud.isOpen)

            openRow

            // Kept in the hierarchy even while hidden: a view that is inserted on show would
            // appear at its final offset instead of sliding out of the notch.
            Text(hud.flag ?? "")
                .font(.system(size: geometry.flagSize))
                .scaleEffect(hud.isOpen ? 1.25 : showsFlag ? 1 : 0.35)
                .opacity(showsFlag ? 1 : 0)
                .blur(radius: showsFlag ? 0 : 3)
                .offset(x: flagOffset, y: hud.isOpen ? rowOffset : 0)
                .frame(height: geometry.notchHeight)
                .animation(flagSpring, value: hud.isExpanded)
                .animation(flagSpring, value: hud.side)
                .animation(openSpring, value: hud.isOpen)

            if hud.isExpanded, let activity = hud.activity {
                DictationIndicator(activity: activity, level: CGFloat(hud.level))
                    .frame(width: geometry.activityWidth, height: geometry.notchHeight)
                    .offset(x: activityOffset)
                    .transition(.opacity)
            }
        }
        .frame(
            width: geometry.panelSize.width, height: geometry.panelSize.height, alignment: .top)
    }

    /// Says that this is a staging build.
    private var tape: some View {
        Text("STAGING")
            .font(.system(size: 8, weight: .heavy))
            .kerning(1.5)
            .foregroundStyle(.white)
            .fixedSize()
            .frame(maxWidth: .infinity)
            .frame(height: tapeHeight)
            .background(.red)
            .opacity(tapeHeight > 0 ? 1 : 0)
    }

    /// Name and button of the open panel; the flag beside them is the one from the wing.
    private var openRow: some View {
        HStack(spacing: 10) {
            Text(hud.sourceName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
            Button(action: hud.openSettings) {
                Label("Settings", systemImage: "gearshape.fill")
            }
            .buttonStyle(NotchButtonStyle())
        }
        .padding(.leading, 62)
        .padding(.trailing, 22)
        .frame(width: geometry.openSize.width, height: geometry.openRowHeight - 6)
        .offset(y: geometry.notchHeight)
        // Grows out of the notch with the body, a touch behind it when opening.
        .scaleEffect(hud.isOpen ? 1 : 0.82, anchor: .top)
        .opacity(hud.isOpen ? 1 : 0)
        .blur(radius: hud.isOpen ? 0 : 6)
        .animation(
            hud.isOpen ? openSpring.delay(0.05) : .easeOut(duration: 0.12), value: hud.isOpen)
        .allowsHitTesting(hud.isOpen)
        .accessibilityHidden(!hud.isOpen)
    }
}

private struct NotchButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                Capsule().fill(
                    .white.opacity(configuration.isPressed ? 0.32 : isHovered ? 0.24 : 0.15)))
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
