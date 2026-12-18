import QtQuick
import Yasb.Themes

// Tokyo Night when Windows is dark, Tokyo Night Day when it is light
Theme {
    id: tokyoNight

    component Palette: QtObject {
        property color accent
        property color onAccent
        property color red
        property color yellow
        property color green
        property color text
        property color subtext
        property color overlay1
        property color overlay0
        property color surface2
        property color surface1
        property color surface0
        property color base
        property color mantle
        property color crust
    }

    readonly property Palette night: Palette {
        accent: "#7AA2F7"
        onAccent: "#16161E"
        red: "#F7768E"
        yellow: "#E0AF68"
        green: "#9ECE6A"
        text: "#D5DEF8"
        subtext: "#A9B1D6"
        overlay1: "#A0ABD3"
        overlay0: "#565F89"
        surface2: "#414868"
        surface1: "#3B4261"
        surface0: "#292E42"
        base: "#1A1B26"
        mantle: "#16161E"
        crust: "#0C0E14"
    }

    // Day's yellow is a brown, so warnings use its orange
    readonly property Palette day: Palette {
        accent: "#14468F"
        onAccent: "#FFFFFF"
        red: "#8C1942"
        yellow: "#703500"
        green: "#2E4E20"
        text: "#142C58"
        subtext: "#33416D"
        overlay1: "#39496B"
        overlay0: "#848CB5"
        surface2: "#A1A6C5"
        surface1: "#A8AECB"
        surface0: "#C4C8DA"
        base: "#E1E2E7"
        mantle: "#D0D5E3"
        crust: "#C1C9DF"
    }

    readonly property Palette palette: dark ? night : day
    readonly property color ruvezFocusRing: dark ? "#ADC6FC" : palette.text

    colors {
        text: palette.text
        textSecondary: palette.subtext
        textTertiary: palette.overlay1
        textDisabled: palette.overlay0
        textOnAccent: palette.onAccent
        background: palette.base
        backgroundSecondary: palette.mantle
        card: Qt.alpha(palette.surface0, 0.5)
        cardBorder: Qt.alpha(palette.crust, 0.5)
        border: palette.surface1
        divider: Qt.alpha(palette.surface1, 0.6)
        hover: Qt.alpha(palette.surface1, 0.5)
        pressed: Qt.alpha(palette.surface1, 0.3)
        selected: Qt.alpha(palette.surface1, 0.5)
        control: Qt.alpha(palette.surface0, 0.8)
        controlHover: Qt.alpha(palette.surface1, 0.8)
        controlPressed: Qt.alpha(palette.surface0, 0.5)
        controlBorder: Qt.alpha(palette.surface2, 0.4)
        smoke: Qt.alpha(palette.crust, 0.4)
        accent: palette.accent
        success: palette.green
        warning: palette.yellow
        critical: palette.red
    }

    menu.background: palette.mantle
}
