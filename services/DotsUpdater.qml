pragma Singleton

import qs
import QtQuick
import Quickshell

Singleton {
    id: root

    function runSystemUpdate() {
        Quickshell.execDetached([
            "kitty", "--hold",
            "fish", "-i", "-l", "-c",
            "if type -q yay; yay -Syu --combinedupgrade=false; else if type -q paru; paru -Syu; else; sudo pacman -Syu; end"
        ])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    // Merges upstream into this checkout, so local commits survive the update
    function runUpdateDots() {
        Quickshell.execDetached(["kitty", "--hold", "bash", Quickshell.shellPath("scripts/update-dots.sh")])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }
}
