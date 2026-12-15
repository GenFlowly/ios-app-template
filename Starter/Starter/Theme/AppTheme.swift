import DesignKit
import SwiftUI

/// This app's look. The palette lives in Assets.xcassets/Palette, one colour set per colour with light and dark
/// values; this file maps it to the component library's roles and picks the fonts, spacing and corner radii.
/// The palette it ships with is a neutral placeholder: replace it with the app's own.
extension Theme {
    static let app = Theme(
        colors: Colors(
            primary: palette("primary"), onPrimary: palette("onPrimary"),
            secondary: palette("secondary"), onSecondary: palette("onSecondary"),
            background: palette("background"), surface: palette("surface"), surfaceVariant: palette("surfaceVariant"),
            textPrimary: palette("textPrimary"), textSecondary: palette("textSecondary"),
            border: palette("border"), focus: palette("focus"),
            success: palette("success"), warning: palette("warning"),
            danger: palette("danger"), onDanger: palette("onDanger")
        ),
        fonts: Fonts(
            largeTitle: .system(.largeTitle, weight: .bold),
            title: .system(.title2, weight: .bold),
            headline: .system(.headline),
            body: .system(.body),
            callout: .system(.callout),
            caption: .system(.caption),
            label: .system(.caption, weight: .semibold)
        ),
        spacing: Scale(xs: 4, s: 8, m: 12, l: 16, xl: 24),
        radii: Scale(xs: 4, s: 8, m: 10, l: 14, xl: 20)
    )

    private static func palette(_ name: String) -> Color { Color("Palette/\(name)") }
}
