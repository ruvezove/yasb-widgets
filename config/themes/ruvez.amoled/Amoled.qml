import QtQuick
import Yasb.Themes

Theme {
    id: amoled

    readonly property string ruvezAppearanceProfile: "ruvez.amoled"
    readonly property real cornerRadius: 8
    readonly property color ruvezFocusRing: colors.accent

    colors {
        text: "#f5f7fa"
        textSecondary: "#b9c0ca"
        textTertiary: "#89939f"
        textDisabled: "#646d79"
        textOnAccent: "#000000"
        background: "#000000"
        backgroundSecondary: "#000000"
        card: "#000000"
        cardBorder: "#262626"
        border: "#323232"
        divider: "#232323"
        hover: "#101010"
        pressed: "#0b0b0b"
        selected: "#1e1e1e"
        control: "#121212"
        controlHover: "#1c1c1c"
        controlPressed: "#080808"
        controlBorder: "#373737"
        smoke: Qt.alpha("#000000", 0.55)
        accent: "#80c9ff"
        success: "#79da9c"
        warning: "#ffd082"
        critical: "#ff8096"
    }

    bar.background: colors.background
    popup.background: colors.background
    popup.radius: amoled.cornerRadius
    menu.background: colors.background
    menu.radius: amoled.cornerRadius
}
