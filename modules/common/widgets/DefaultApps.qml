import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Default apps for xdg-open, one row per kind of file or link.
 * scripts/defaultapps/default_apps.py does the reading and writing.
 */
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 8

    property var categories: ({})
    property bool loaded: false
    property string error: ""

    function run(args) {
        if (proc.running) return
        proc.command = ["/usr/bin/python3", `${Directories.scriptPath}/defaultapps/default_apps.py`, ...args]
        proc.running = true
    }

    function refresh() {
        root.run(["list"])
    }

    // Pages are created when the shell starts, so only read once settings opens.
    // Reading again on every open picks up newly installed apps.
    Component.onCompleted: if (GlobalStates.settingsOpen) root.refresh()
    Connections {
        target: GlobalStates
        function onSettingsOpenChanged() {
            if (GlobalStates.settingsOpen) root.refresh()
        }
    }

    Process {
        id: proc
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errorOutput }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.error = errorOutput.text.trim().split("\n").pop()
                // Put the rows back to what is really set
                root.categories = Object.assign({}, root.categories)
                return
            }
            try {
                root.categories = JSON.parse(output.text)
                root.loaded = true
                root.error = ""
            } catch (e) {
                root.error = String(e)
            }
        }
    }

    component AppRow: ConfigComboBox {
        id: row
        required property string category
        readonly property var info: root.categories[row.category] ?? null
        readonly property var apps: row.info?.options ?? []
        readonly property var others: row.info?.others ?? []

        fieldWidth: 260
        fixedWidth: true
        searchable: row.apps.length > 8
        enabled: row.apps.length > 0 && !proc.running
        currentValue: row.info?.current ?? ""
        description: row.others.length > 0
            ? Translation.tr("Some types open with %1. Pick an app to use it for all.").arg(row.others.join(", "))
            : ""
        model: {
            if (!root.loaded) return [{ displayName: "…", value: "" }]
            if (row.apps.length === 0) return [{ displayName: Translation.tr("No app installed"), value: "" }]
            if (row.currentValue === "") return [{ displayName: Translation.tr("Not set"), value: "" }, ...row.apps]
            return row.apps
        }
        onSelected: newValue => {
            if (newValue !== "") root.run(["set", row.category, newValue])
        }
    }

    GroupedList {
        AppRow { category: "browser";       buttonIcon: "language";      text: Translation.tr("Web browser") }
        AppRow { category: "email";         buttonIcon: "mail";          text: Translation.tr("Email") }
        AppRow { category: "files";         buttonIcon: "folder";        text: Translation.tr("File manager") }
        AppRow { category: "images";        buttonIcon: "image";         text: Translation.tr("Images") }
        AppRow { category: "video";         buttonIcon: "movie";         text: Translation.tr("Videos") }
        AppRow { category: "music";         buttonIcon: "music_note";    text: Translation.tr("Music") }
        AppRow { category: "pdf";           buttonIcon: "picture_as_pdf"; text: Translation.tr("PDF") }
        AppRow { category: "text";          buttonIcon: "code";          text: Translation.tr("Text and code") }
        AppRow { category: "documents";     buttonIcon: "description";   text: Translation.tr("Documents") }
        AppRow { category: "spreadsheets";  buttonIcon: "table";         text: Translation.tr("Spreadsheets") }
        AppRow { category: "presentations"; buttonIcon: "slideshow";     text: Translation.tr("Presentations") }
        AppRow { category: "archives";      buttonIcon: "folder_zip";    text: Translation.tr("Archives") }
        AppRow { category: "torrents";      buttonIcon: "download";      text: Translation.tr("Torrents") }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        visible: root.error.length > 0
        wrapMode: Text.Wrap
        color: Appearance.colors.colError
        font.pixelSize: Appearance.font.pixelSize.small
        text: Translation.tr("Couldn't read or change default apps: %1").arg(root.error)
    }
}
