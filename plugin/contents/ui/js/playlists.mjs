// Themed playlists: pure helpers shared by the config dialog and the wallpaper.
//
// A playlist is { id, name, items: [workshopid], order, interval }. The list is
// stored as "Playlists" in the shared global config so every screen sees it.
// Every helper returns new arrays/objects so QML bindings notice the change.

export const Order = Object.freeze({ Sequential: "sequential", Shuffle: "shuffle" });

export const MinInterval = 1;          // minutes
export const MaxInterval = 24 * 60;    // minutes
export const DefaultInterval = 30;     // minutes

function clampInterval(value) {
    const n = Math.round(Number(value));
    if (!Number.isFinite(n)) return DefaultInterval;
    return Math.min(MaxInterval, Math.max(MinInterval, n));
}

// Lists stored in the global config come back from C++ as Qt sequence
// wrappers: array-like, but Array.isArray() is false for them.
function toArray(value) {
    if (Array.isArray(value)) return value;
    if (value && typeof value === "object" && typeof value.length === "number")
        return Array.from(value);
    return null;
}

function normalizeOne(raw) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
    if (typeof raw.id !== "string" || raw.id === "") return null;
    const items = [];
    const rawItems = toArray(raw.items);
    if (rawItems) {
        for (const item of rawItems) {
            if (typeof item === "string" && item !== "" && !items.includes(item))
                items.push(item);
        }
    }
    return {
        id: raw.id,
        name: typeof raw.name === "string" && raw.name.trim() !== "" ? raw.name.trim() : "Playlist",
        items: items,
        order: raw.order === Order.Shuffle ? Order.Shuffle : Order.Sequential,
        interval: clampInterval(raw.interval ?? DefaultInterval)
    };
}

// Accepts whatever was stored (possibly hand-edited) and returns a valid list.
export function normalize(raw) {
    const list = toArray(raw);
    if (!list) return [];
    const seen = new Set();
    const result = [];
    for (const entry of list) {
        const playlist = normalizeOne(entry);
        if (!playlist || seen.has(playlist.id)) continue;
        seen.add(playlist.id);
        result.push(playlist);
    }
    return result;
}

export function find(playlists, id) {
    if (!id || !Array.isArray(playlists)) return null;
    return playlists.find(p => p.id === id) || null;
}

function uniqueName(playlists, base) {
    const names = new Set(playlists.map(p => p.name));
    if (!names.has(base)) return base;
    for (let i = 2; ; i++) {
        const name = `${base} ${i}`;
        if (!names.has(name)) return name;
    }
}

function newId(playlists, now, random) {
    const ids = new Set(playlists.map(p => p.id));
    const base = "pl-" + now.toString(36) + "-" + Math.floor(random() * 1e8).toString(36);
    if (!ids.has(base)) return base;
    for (let i = 2; ; i++) {
        if (!ids.has(`${base}-${i}`)) return `${base}-${i}`;
    }
}

// Returns { playlists, id } with the new playlist appended.
export function create(playlists, name, items = [], now = Date.now(), random = Math.random) {
    const id = newId(playlists, now, random);
    const base = typeof name === "string" && name.trim() !== "" ? name.trim() : "New playlist";
    const playlist = normalizeOne({ id: id, name: uniqueName(playlists, base), items: items });
    return { playlists: [...playlists, playlist], id: id };
}

function update(playlists, id, change) {
    return playlists.map(p => p.id === id ? normalizeOne(Object.assign({}, p, change(p))) : p);
}

export function remove(playlists, id) {
    return playlists.filter(p => p.id !== id);
}

export function rename(playlists, id, name) {
    if (typeof name !== "string" || name.trim() === "") return playlists;
    const others = playlists.filter(p => p.id !== id);
    return update(playlists, id, () => ({ name: uniqueName(others, name.trim()) }));
}

export function setOrder(playlists, id, order) {
    return update(playlists, id, () => ({ order: order }));
}

export function setIntervalMinutes(playlists, id, minutes) {
    return update(playlists, id, () => ({ interval: minutes }));
}

export function removeItem(playlists, id, workshopid) {
    return update(playlists, id, p => ({ items: p.items.filter(i => i !== workshopid) }));
}

export function toggleItem(playlists, id, workshopid) {
    return update(playlists, id, p => ({
        items: p.items.includes(workshopid)
            ? p.items.filter(i => i !== workshopid)
            : [...p.items, workshopid]
    }));
}

// Moves an item by delta positions (-1 up, +1 down), clamped to the list.
export function moveItem(playlists, id, workshopid, delta) {
    return update(playlists, id, p => {
        const items = [...p.items];
        const from = items.indexOf(workshopid);
        if (from < 0) return {};
        const to = Math.min(items.length - 1, Math.max(0, from + delta));
        items.splice(from, 1);
        items.splice(to, 0, workshopid);
        return { items: items };
    });
}

// Names of all playlists that contain the wallpaper.
export function playlistsOf(playlists, workshopid) {
    return playlists.filter(p => p.items.includes(workshopid)).map(p => p.name);
}

// Picks the next wallpaper of a playlist.
//   current     workshopid now shown (may be outside the playlist)
//   isAvailable workshopid -> bool, false for unsubscribed/missing wallpapers
//   played      workshopids already shown in this shuffle round
// Returns { id, played }; id is "" when nothing in the playlist is available.
// Sequential continues after the current item and wraps around. Shuffle shows
// every available item once before any repeats and never repeats back to back.
export function next(playlist, current, isAvailable = () => true, played = [], random = Math.random) {
    if (!playlist) return { id: "", played: [] };
    const available = playlist.items.filter(i => isAvailable(i));
    if (available.length === 0) return { id: "", played: [] };

    if (playlist.order !== Order.Shuffle) {
        const items = playlist.items;
        const start = items.indexOf(current);
        for (let step = 1; step <= items.length; step++) {
            const candidate = items[(start + step + items.length) % items.length];
            if (isAvailable(candidate)) return { id: candidate, played: [] };
        }
        return { id: "", played: [] };
    }

    let done = new Set(played.filter(i => available.includes(i)));
    done.add(current);
    let remaining = available.filter(i => !done.has(i));
    if (remaining.length === 0) {
        // round finished: start a new one, still avoiding an immediate repeat
        done = new Set([current]);
        remaining = available.filter(i => i !== current);
        if (remaining.length === 0) remaining = available;
    }
    const id = remaining[Math.floor(random() * remaining.length) % remaining.length];
    done.add(id);
    return { id: id, played: [...done].filter(i => available.includes(i)) };
}

// Wallpaper Engine keeps playlists in config.json under
// <user>.general.playlists[] = { name, items: ["C:/.../431960/<id>/scene.json", ...] }.
// Returns [{ name, items: [workshopid] }] for every user section found.
export function fromWallpaperEngineConfig(config) {
    const result = [];
    if (!config || typeof config !== "object") return result;
    const seen = new Set();
    for (const section of Object.values(config)) {
        const lists = section?.general?.playlists;
        if (!Array.isArray(lists)) continue;
        for (const list of lists) {
            if (!list || typeof list.name !== "string" || !Array.isArray(list.items)) continue;
            if (seen.has(list.name)) continue;
            seen.add(list.name);
            const items = [];
            for (const item of list.items) {
                if (typeof item !== "string") continue;
                const parts = item.replace(/\\/g, "/").split("/").filter(s => s !== "");
                const id = parts.length >= 2 ? decodeURIComponent(parts[parts.length - 2]) : "";
                if (id && !items.includes(id)) items.push(id);
            }
            result.push({ name: list.name, items: items });
        }
    }
    return result;
}

// Adds imported Wallpaper Engine playlists, skipping names already present.
export function importLists(playlists, imported, now = Date.now(), random = Math.random) {
    let result = playlists;
    const names = new Set(playlists.map(p => p.name));
    for (const list of imported) {
        if (names.has(list.name)) continue;
        names.add(list.name);
        result = create(result, list.name, list.items, now, random).playlists;
    }
    return result;
}
