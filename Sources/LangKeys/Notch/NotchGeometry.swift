import AppKit

/// Which side of the notch a flag slides out from.
enum NotchSide: String, Codable {
    case left
    case right
}

/// Measurements of the physical notch (or a stand-in pill on displays without one).
///
/// Width/height derivation follows boring.notch's `getClosedNotchSize()`.
struct NotchGeometry {
    let screen: NSScreen
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let hasPhysicalNotch: Bool

    /// How far the black body stretches past the notch to make room for a flag.
    var wingWidth: CGFloat { flagSize + 26 }
    /// How much further it stretches for the dictation indicator beside the flag.
    var activityWidth: CGFloat { 30 }
    var flagSize: CGFloat { (notchHeight * 0.58).rounded() }

    /// The red tape of a staging build hangs below the body, because a real notch would hide it.
    var tapeHeight: CGFloat { AppBuild.isStaging ? 12 : 0 }

    /// The body when the pointer has opened it: the notch, with a row below it.
    var openRowHeight: CGFloat { 54 }
    var openSize: CGSize {
        CGSize(width: max(notchWidth + 150, 340), height: notchHeight + openRowHeight)
    }

    /// The panel is sized for the largest state so it never has to resize mid-animation. The
    /// margin leaves room for the spring to overshoot and for the shadow.
    var panelSize: CGSize {
        CGSize(
            width: max(notchWidth + (wingWidth + activityWidth) * 2 + 24, openSize.width + 60),
            height: openSize.height + 40)
    }

    /// The closed body in screen coordinates, with the wing that is out on one side.
    func closedFrame(wing: CGFloat, side: NotchSide) -> CGRect {
        CGRect(
            x: screen.frame.midX - notchWidth / 2 - (side == .left ? wing : 0),
            y: screen.frame.maxY - notchHeight, width: notchWidth + wing, height: notchHeight)
    }

    var openFrame: CGRect {
        CGRect(
            x: screen.frame.midX - openSize.width / 2, y: screen.frame.maxY - openSize.height - tapeHeight,
            width: openSize.width, height: openSize.height + tapeHeight)
    }

    var panelOrigin: CGPoint {
        CGPoint(
            x: screen.frame.midX - panelSize.width / 2,
            y: screen.frame.maxY - panelSize.height)
    }

    static func current() -> NotchGeometry? {
        let notched = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
        guard let screen = (NSScreen.main?.safeAreaInsets.top ?? 0) > 0
                ? NSScreen.main : (notched ?? NSScreen.main)
        else { return nil }

        let hasNotch = screen.safeAreaInsets.top > 0
        var width: CGFloat = 185
        if let left = screen.auxiliaryTopLeftArea?.width,
            let right = screen.auxiliaryTopRightArea?.width
        {
            // +4 hides the seam between our black body and the real notch cutout.
            width = screen.frame.width - left - right + 4
        }

        return NotchGeometry(
            screen: screen,
            notchWidth: width,
            notchHeight: hasNotch ? screen.safeAreaInsets.top : 32,
            hasPhysicalNotch: hasNotch)
    }
}
