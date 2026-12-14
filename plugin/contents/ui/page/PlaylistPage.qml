import QtQuick 2.6
import QtQuick.Controls 2.3
import QtQuick.Layouts 1.5

import org.kde.kirigami 2.6 as Kirigami

import ".."
import "../js/playlists.mjs" as Playlists
import "../js/utils.mjs" as Utils

// Themed playlists: create them, choose how they play and start one.
// root (config.qml) owns the list: edits are saved on Apply, Play and Stop act at once.
RowLayout {
    id: playlistPage
    Kirigami.Theme.inherit: true
    spacing: Kirigami.Units.largeSpacing

    property string selectedId: ""
    readonly property var selected: Playlists.find(root.playlists, selectedId)
        || (root.playlists.length ? root.playlists[0] : null)
    readonly property string currentId: selected ? selected.id : ""
    readonly property bool following: Boolean(settingPage.followSteamUser)

    // bumped when the wallpaper scan finishes, so titles and thumbnails refresh
    property int catalogRev: 0
    Connections {
        target: wpListModel
        function onModelRefreshed() { playlistPage.catalogRev++; }
    }

    function wallpaperInfo(workshopid) {
        playlistPage.catalogRev;
        return wpListModel.findByWorkshopId(workshopid);
    }
    function edit(change) {
        if (!selected) return;
        root.setPlaylists(change(root.playlists, selected.id));
    }
    function isPlaying(id) { return Boolean(id) && root.cfg_ActivePlaylist === id; }
    readonly property bool selectedPlaying: isPlaying(currentId)
    function summary(playlist) {
        const n = playlist.items.length;
        const order = playlist.order === Playlists.Order.Shuffle ? "shuffle" : "in order";
        return `${n} wallpaper${n === 1 ? "" : "s"} · ${order} · every ${playlist.interval} min`;
    }

    // Controls lose their bindings once edited, so fill them when the selection changes.
    function loadSelected() {
        if (!selected) return;
        nameField.text = selected.name;
        orderBox.currentIndex = selected.order === Playlists.Order.Shuffle ? 1 : 0;
        intervalBox.value = selected.interval;
    }
    onCurrentIdChanged: loadSelected()

    function importFromWallpaperEngine() {
        const path = wpListModel.globalConfigPath;
        if (!path) {
            showMessage("Wallpaper Engine's config.json was not found in the Steam library.", Kirigami.MessageType.Warning);
            return;
        }
        pyext.readfile(Common.urlNative(path)).then(text => {
            const lists = Playlists.fromWallpaperEngineConfig(Utils.parseJson(text));
            const merged = Playlists.importLists(root.playlists, lists);
            const added = merged.length - root.playlists.length;
            if (added > 0) root.setPlaylists(merged);
            showMessage(lists.length === 0
                ? "Wallpaper Engine has no playlists to import."
                : added === 0 ? "All Wallpaper Engine playlists are already here."
                : `Imported ${added} playlist${added === 1 ? "" : "s"} from Wallpaper Engine.`,
                added > 0 ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information);
        }).catch(error => showMessage("Cannot read Wallpaper Engine's config.json: " + error,
                                      Kirigami.MessageType.Error));
    }
    function showMessage(text, type) {
        message.text = text;
        message.type = type;
        message.visible = true;
    }

    // ---- left: the playlists ----
    ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.fillHeight: true

        RowLayout {
            Layout.fillWidth: true
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 4
                text: "Playlists"
            }
            ToolButton {
                icon.name: "list-add"
                display: AbstractButton.IconOnly
                text: "New playlist"
                ToolTip.text: text
                ToolTip.visible: hovered
                onClicked: root.promptNewPlaylist([], id => { playlistPage.selectedId = id; })
            }
            ToolButton {
                icon.name: "document-import"
                display: AbstractButton.IconOnly
                text: "Import playlists from Wallpaper Engine"
                ToolTip.text: text
                ToolTip.visible: hovered
                onClicked: playlistPage.importFromWallpaperEngine()
            }
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                id: playlistList
                clip: true
                model: root.playlists
                delegate: ItemDelegate {
                    width: ListView.view.width
                    highlighted: modelData.id === playlistPage.currentId
                    onClicked: playlistPage.selectedId = modelData.id
                    contentItem: RowLayout {
                        Kirigami.Icon {
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: implicitWidth
                            source: playlistPage.isPlaying(modelData.id)
                                ? "media-playback-start" : "view-media-playlist"
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.bold: playlistPage.isPlaying(modelData.id)
                            }
                            Label {
                                Layout.fillWidth: true
                                text: playlistPage.summary(modelData)
                                elide: Text.ElideRight
                                opacity: 0.7
                                font: Kirigami.Theme.smallFont
                            }
                        }
                    }
                }
            }
        }
        Label {
            Layout.fillWidth: true
            visible: root.playlists.length === 0
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: "No playlists yet. Create one with + or import your Wallpaper Engine playlists."
        }
    }

    Kirigami.Separator {
        Layout.fillHeight: true
    }

    // ---- right: the selected playlist ----
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Kirigami.InlineMessage {
            id: message
            Layout.fillWidth: true
            visible: false
            showCloseButton: true
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: playlistPage.following
            type: Kirigami.MessageType.Warning
            text: "Follow Wallpaper Engine is on (Settings tab). Turn it off to play playlists."
        }

        Label {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !playlistPage.selected
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: "Group wallpapers by theme into playlists, then play one: "
                + "the wallpaper changes on its own at the interval you choose."
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: Boolean(playlistPage.selected)

            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: nameField
                    Layout.fillWidth: true
                    placeholderText: "Playlist name"
                    onEditingFinished: {
                        if (!playlistPage.selected || text === playlistPage.selected.name) return;
                        playlistPage.edit((list, id) => Playlists.rename(list, id, text));
                        text = playlistPage.selected.name; // empty or duplicate names get fixed up
                    }
                }
                Button {
                    readonly property bool playing: playlistPage.selectedPlaying
                    text: playing ? "Stop" : "Play"
                    icon.name: playing ? "media-playback-stop" : "media-playback-start"
                    enabled: playing || (playlistPage.selected && playlistPage.selected.items.length > 0)
                    onClicked: root.setActivePlaylist(playing ? "" : playlistPage.currentId)
                }
                ToolButton {
                    icon.name: "edit-delete"
                    display: AbstractButton.IconOnly
                    text: "Delete playlist"
                    ToolTip.text: text
                    ToolTip.visible: hovered
                    onClicked: deleteDialog.open()
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: playlistPage.selectedPlaying ? 1 : 0.7
                font.bold: playlistPage.selectedPlaying
                text: playlistPage.selectedPlaying
                    ? `Playing ${root.cfg_GlobalMode ? "on all screens" : "on this screen"}.`
                    : "Not playing. Play starts it right away; other edits are saved with Apply."
            }

            RowLayout {
                Layout.fillWidth: true
                Label { text: "Order" }
                ComboBox {
                    id: orderBox
                    model: ["In order", "Shuffle"]
                    onActivated: index => playlistPage.edit((list, id) => Playlists.setOrder(
                        list, id, index === 1 ? Playlists.Order.Shuffle : Playlists.Order.Sequential))
                }
                Item { implicitWidth: Kirigami.Units.largeSpacing }
                Label { text: "Change every" }
                SpinBox {
                    id: intervalBox
                    from: Playlists.MinInterval
                    to: Playlists.MaxInterval
                    editable: true
                    onValueModified: playlistPage.edit((list, id) => Playlists.setIntervalMinutes(list, id, value))
                }
                Label { text: "minutes" }
                Item { Layout.fillWidth: true }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: playlistPage.selected ? `Wallpapers (${playlistPage.selected.items.length})` : ""
                }
                Button {
                    text: "Add wallpapers"
                    icon.name: "list-add"
                    onClicked: root.pickWallpapers(playlistPage.currentId)
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.7
                visible: playlistPage.selected && playlistPage.selected.items.length === 0
                text: "This playlist is empty. Press Add wallpapers, then click the wallpapers you want."
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ListView {
                    id: itemList
                    objectName: "playlistItems"
                    clip: true
                    spacing: Kirigami.Units.smallSpacing
                    model: playlistPage.selected ? playlistPage.selected.items : []
                    delegate: ItemDelegate {
                        id: itemDelegate
                        width: ListView.view.width
                        readonly property var info: playlistPage.wallpaperInfo(modelData)
                        readonly property int count: ListView.view.count
                        contentItem: RowLayout {
                            Rectangle {
                                implicitWidth: Kirigami.Units.gridUnit * 5
                                implicitHeight: implicitWidth * 9 / 16
                                color: Kirigami.Theme.alternateBackgroundColor
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: Kirigami.Units.iconSizes.medium
                                    height: width
                                    source: itemDelegate.info ? "view-preview" : "dialog-warning"
                                    visible: !thumb.visible
                                }
                                Image {
                                    id: thumb
                                    anchors.fill: parent
                                    source: itemDelegate.info ? Common.getWpModelPreviewSource(itemDelegate.info) : ""
                                    sourceSize.width: width
                                    sourceSize.height: height
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    visible: status === Image.Ready
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    // Workshop titles are written by wallpaper authors: never markup
                                    textFormat: Text.PlainText
                                    text: itemDelegate.info ? itemDelegate.info.title : "Not installed"
                                }
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    opacity: 0.7
                                    font: Kirigami.Theme.smallFont
                                    text: itemDelegate.info
                                        ? `${itemDelegate.info.type} · ${modelData}`
                                        : `${modelData} · skipped while playing`
                                }
                            }
                            ToolButton {
                                icon.name: "go-up"
                                display: AbstractButton.IconOnly
                                text: "Move up"
                                enabled: index > 0
                                onClicked: playlistPage.edit((list, id) => Playlists.moveItem(list, id, modelData, -1))
                            }
                            ToolButton {
                                icon.name: "go-down"
                                display: AbstractButton.IconOnly
                                text: "Move down"
                                enabled: index < itemDelegate.count - 1
                                onClicked: playlistPage.edit((list, id) => Playlists.moveItem(list, id, modelData, 1))
                            }
                            ToolButton {
                                icon.name: "list-remove"
                                display: AbstractButton.IconOnly
                                text: "Remove from playlist"
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                onClicked: playlistPage.edit((list, id) => Playlists.removeItem(list, id, modelData))
                            }
                        }
                    }
                }
            }
        }
    }

    Dialog {
        id: deleteDialog
        title: "Delete playlist"
        width: Kirigami.Units.gridUnit * 22
        modal: true
        anchors.centerIn: Overlay.overlay
        standardButtons: Dialog.Ok | Dialog.Cancel
        Label {
            wrapMode: Text.WordWrap
            text: playlistPage.selected
                ? `Delete “${playlistPage.selected.name}”? The wallpapers stay installed.` : ""
        }
        onAccepted: {
            root.setPlaylists(Playlists.remove(root.playlists, playlistPage.currentId));
            playlistPage.selectedId = "";
        }
    }
}
