import QtQuick
import QtTest
import "../../plugin/contents/ui/js/playlists.mjs" as Playlists

TestCase {
    name: "Playlists"

    function fixedRandom(value) { return () => value; }

    function makeList(order) {
        return Playlists.normalize([{
            id: "a", name: "Space", items: ["1", "2", "3", "4"], order: order, interval: 10
        }]);
    }

    function test_normalize_dropsInvalidEntries() {
        const list = Playlists.normalize([
            null, 5, [], { name: "no id" },
            { id: "x", name: "  Rain ", items: ["1", "1", 2, "", "3"], order: "bogus", interval: -4 },
            { id: "x", name: "duplicate id" },
            { id: "y", name: "", interval: "99999" }
        ]);
        compare(list.length, 2);
        compare(list[0].name, "Rain");
        compare(list[0].items, ["1", "3"]);
        compare(list[0].order, Playlists.Order.Sequential);
        compare(list[0].interval, Playlists.MinInterval);
        compare(list[1].name, "Playlist");
        compare(list[1].interval, Playlists.MaxInterval);
        compare(Playlists.normalize("not a list"), []);
    }

    // What GlobalConfig.get() returns: Qt sequence wrappers, not JS arrays.
    QtObject {
        id: fromCpp
        property list<var> playlists: [{ id: "q", name: "Qt", items: ["7", "8"], order: "shuffle", interval: 3 }]
    }

    function test_normalize_acceptsQtSequences() {
        verify(!Array.isArray(fromCpp.playlists), "test really uses a Qt sequence");
        const list = Playlists.normalize(fromCpp.playlists);
        compare(list.length, 1);
        compare(list[0].items, ["7", "8"]);
        verify(Array.isArray(list[0].items));
        compare(list[0].interval, 3);
    }

    function test_create_uniqueNamesAndIds() {
        let r = Playlists.create([], "Space", [], 1000, fixedRandom(0.5));
        r = Playlists.create(r.playlists, "Space", [], 1000, fixedRandom(0.5));
        compare(r.playlists.length, 2);
        compare(r.playlists[1].name, "Space 2");
        verify(r.playlists[0].id !== r.playlists[1].id);
        compare(Playlists.create([], "  ").playlists[0].name, "New playlist");
    }

    function test_editing() {
        let list = makeList();
        list = Playlists.toggleItem(list, "a", "5");
        compare(list[0].items, ["1", "2", "3", "4", "5"]);
        list = Playlists.toggleItem(list, "a", "2");
        compare(list[0].items, ["1", "3", "4", "5"]);
        list = Playlists.moveItem(list, "a", "5", -1);
        compare(list[0].items, ["1", "3", "5", "4"]);
        list = Playlists.moveItem(list, "a", "1", -1);
        compare(list[0].items, ["1", "3", "5", "4"]);
        list = Playlists.setOrder(list, "a", "shuffle");
        compare(list[0].order, "shuffle");
        list = Playlists.setIntervalMinutes(list, "a", 45);
        compare(list[0].interval, 45);
        list = Playlists.rename(list, "a", "Neon");
        compare(list[0].name, "Neon");
        compare(Playlists.rename(list, "a", " ")[0].name, "Neon");
        compare(Playlists.playlistsOf(list, "3"), ["Neon"]);
        compare(Playlists.remove(list, "a"), []);
    }

    function test_sequential_wrapsAndSkipsMissing() {
        const p = makeList()[0];
        compare(Playlists.next(p, "1").id, "2");
        compare(Playlists.next(p, "4").id, "1");
        compare(Playlists.next(p, "not-in-list").id, "1");
        compare(Playlists.next(p, "1", id => id !== "2").id, "3");
        compare(Playlists.next(p, "3", id => id === "3").id, "3");
        compare(Playlists.next(p, "1", () => false).id, "");
        compare(Playlists.next(null, "1").id, "");
    }

    function test_shuffle_playsEveryItemBeforeRepeating() {
        const p = makeList("shuffle")[0];
        let current = "1";
        let played = [];
        const seen = [];
        let seed = 0.13;
        const random = () => { seed = (seed * 9301 + 0.49297) % 1; return seed; };
        for (let i = 0; i < 3; i++) {
            const r = Playlists.next(p, current, () => true, played, random);
            verify(r.id !== current, "no back-to-back repeat");
            seen.push(r.id);
            current = r.id;
            played = r.played;
        }
        compare([...seen, "1"].sort(), ["1", "2", "3", "4"]);
        // round finished: the next pick starts over but avoids the current one
        const r = Playlists.next(p, current, () => true, played, random);
        verify(r.id !== current);
    }

    function test_shuffle_singleItem() {
        const p = Playlists.normalize([{ id: "s", items: ["7"], order: "shuffle" }])[0];
        compare(Playlists.next(p, "7").id, "7");
        compare(Playlists.next(p, "").id, "7");
    }

    function test_fromWallpaperEngineConfig() {
        const config = {
            steamuser: { general: { playlists: [
                { name: "Chill", items: [
                    "C:/Program Files (x86)/Steam/steamapps/workshop/content/431960/111/scene.json",
                    "C:\\Steam\\steamapps\\workshop\\content\\431960\\222\\index.html",
                    "file:///home/u/.steam/steam/steamapps/workshop/content/431960/111/scene.json",
                    42
                ] },
                { name: "Broken" }
            ] } },
            other: { general: { playlists: [{ name: "Chill", items: [] }, { name: "Neon", items: [] }] } },
            version: 3
        };
        const lists = Playlists.fromWallpaperEngineConfig(config);
        compare(lists.length, 2);
        compare(lists[0].name, "Chill");
        compare(lists[0].items, ["111", "222"]);
        compare(lists[1].name, "Neon");

        const merged = Playlists.importLists(makeList(), lists, 5, fixedRandom(0.1));
        compare(merged.length, 3);
        const again = Playlists.importLists(merged, lists, 6, fixedRandom(0.1));
        compare(again.length, 3);
    }
}
