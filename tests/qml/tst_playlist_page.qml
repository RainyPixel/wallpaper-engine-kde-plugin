import QtQuick
import QtQuick.Controls
import QtTest
import "../../plugin/contents/ui/page" as Pages
import "../../plugin/contents/ui/js/playlists.mjs" as Playlists

// Loads the real Playlists tab with stand-ins for what config.qml provides.
Item {
    id: window
    width: 900
    height: 600

    Item {
        id: root
        property var playlists: []
        property string cfg_ActivePlaylist: ""
        property bool cfg_GlobalMode: false
        property int changes: 0
        property string pickedPlaylist: ""
        function setPlaylists(list) {
            playlists = list;
            if (cfg_ActivePlaylist && !Playlists.find(list, cfg_ActivePlaylist))
                cfg_ActivePlaylist = "";
            changes++;
        }
        function setActivePlaylist(id) {
            cfg_ActivePlaylist = id;
            return true;
        }
        function pickWallpapers(id) {
            pickedPlaylist = id;
        }
        function promptNewPlaylist(items, done) {
            const created = Playlists.create(playlists, "Prompted", items);
            setPlaylists(created.playlists);
            if (done) done(created.id);
        }
    }
    QtObject {
        id: wpListModel
        signal modelRefreshed
        property string globalConfigPath: "/steam/wallpaper_engine/config.json"
        function findByWorkshopId(id) {
            return id === "111" ? { workshopid: "111", title: "Nebula", type: "scene",
                                    path: "file:///nowhere/111", preview: "" } : null;
        }
    }
    QtObject {
        id: settingPage
        property string followSteamUser: ""
    }
    QtObject {
        id: pyext
        property string readPath: ""
        function readfile(path) {
            readPath = path;
            return Promise.resolve(JSON.stringify({ steamuser: { general: { playlists: [
                { name: "Chill", items: ["C:/x/431960/111/scene.json"] }
            ] } } }));
        }
    }

    Component {
        id: pageComponent
        Pages.PlaylistPage {
            anchors.fill: parent
        }
    }

    TestCase {
        name: "PlaylistPage"
        when: windowShown

        function init() {
            root.playlists = Playlists.normalize([
                { id: "a", name: "Space", items: ["111", "999"], order: "shuffle", interval: 15 },
                { id: "b", name: "Rain", items: [] }
            ]);
            root.cfg_ActivePlaylist = "";
            root.changes = 0;
            root.pickedPlaylist = "";
        }

        function findChild(item, predicate) {
            if (predicate(item)) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = findChild(kids[i], predicate);
                if (found) return found;
            }
            if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
                const found = findChild(item.contentItem, predicate);
                if (found) return found;
            }
            return null;
        }
        function button(page, text) {
            return findChild(page, c => c instanceof Button && c.text === text);
        }

        function test_selectionFillsEditor() {
            const page = createTemporaryObject(pageComponent, window);
            verify(page);
            compare(page.currentId, "a");
            const name = findChild(page, c => c instanceof TextField);
            compare(name.text, "Space");
            const spin = findChild(page, c => c instanceof SpinBox);
            compare(spin.value, 15);
            const combo = findChild(page, c => c instanceof ComboBox);
            compare(combo.currentIndex, 1);

            page.selectedId = "b";
            compare(name.text, "Rain");
            compare(spin.value, Playlists.DefaultInterval);
            compare(combo.currentIndex, 0);
        }

        function test_playStop() {
            const page = createTemporaryObject(pageComponent, window);
            const play = button(page, "Play");
            verify(play);
            verify(play.enabled);
            mouseClick(play);
            compare(root.cfg_ActivePlaylist, "a");
            verify(page.selectedPlaying, "Play acts without Apply");
            const stop = button(page, "Stop");
            verify(stop);
            mouseClick(stop);
            compare(root.cfg_ActivePlaylist, "");

            page.selectedId = "b"; // empty playlist cannot be started
            verify(!button(page, "Play").enabled);
        }

        function test_selectedPlaying() {
            const page = createTemporaryObject(pageComponent, window);
            verify(!page.selectedPlaying);
            root.cfg_ActivePlaylist = "a";
            verify(page.selectedPlaying);
            page.selectedId = "b";
            verify(!page.selectedPlaying, "another playlist plays");
        }

        function test_addWallpapersOpensPickingMode() {
            const page = createTemporaryObject(pageComponent, window);
            page.selectedId = "b";
            const add = button(page, "Add wallpapers");
            verify(add);
            mouseClick(add);
            compare(root.pickedPlaylist, "b");
        }

        function test_editsGoThroughRoot() {
            const page = createTemporaryObject(pageComponent, window);
            page.edit((list, id) => Playlists.setIntervalMinutes(list, id, 42));
            compare(root.playlists[0].interval, 42);
            compare(root.changes, 1);
            root.cfg_ActivePlaylist = "a";
            root.setPlaylists(Playlists.remove(root.playlists, "a"));
            compare(root.cfg_ActivePlaylist, "", "deleting the playing playlist stops it");
            compare(page.currentId, "b");
        }

        function test_importFromWallpaperEngine() {
            const page = createTemporaryObject(pageComponent, window);
            page.importFromWallpaperEngine();
            tryVerify(() => root.playlists.length === 3);
            compare(root.playlists[2].name, "Chill");
            compare(root.playlists[2].items, ["111"]);
            compare(pyext.readPath, "/steam/wallpaper_engine/config.json");
            page.importFromWallpaperEngine(); // second import adds nothing
            wait(50);
            compare(root.playlists.length, 3);
        }

        function test_missingWallpaperShown() {
            const page = createTemporaryObject(pageComponent, window);
            const list = findChild(page, c => c instanceof ListView && c.objectName === "playlistItems");
            verify(list);
            tryCompare(list, "count", 2);
            tryVerify(() => list.itemAtIndex(0) && list.itemAtIndex(1));
            const labelsOf = row => {
                const labels = [];
                findChild(list.itemAtIndex(row), c => { if (c instanceof Label) labels.push(c.text); return false; });
                return labels;
            };
            verify(labelsOf(0).includes("Nebula"));
            verify(labelsOf(1).includes("Not installed"));
            verify(labelsOf(1).includes("999 · skipped while playing"));
        }
    }
}
