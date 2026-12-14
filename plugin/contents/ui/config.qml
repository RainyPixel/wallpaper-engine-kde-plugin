import QtQuick 2.6
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.5
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.kirigami 2.4 as Kirigami
import com.github.catsout.wallpaperEngineKde

import "page"
import "js/playlists.mjs" as Playlists

ColumnLayout {
    id: root
    spacing: 5

    // Устанавливаем тему для всех дочерних элементов
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false

    // Required by Plasma 6
    property var configDialog
    property var wallpaperConfiguration

    property string cfg_SteamLibraryPath
    property string cfg_WallpaperWorkShopId
    property string cfg_WallpaperSource
    property string cfg_FollowSteamUser
    property string cfg_FilterStr
    property string cfg_ActivePlaylist
    property int    cfg_SortMode

    property alias  cfg_Fps:                 settingPage.cfg_Fps
    property alias  cfg_Volume:              settingPage.cfg_Volume
    property alias  cfg_MpvStats:            settingPage.cfg_MpvStats
    property alias  cfg_SceneCachePasses:    settingPage.cfg_SceneCachePasses
    property alias  cfg_ShareGpuContext:     settingPage.cfg_ShareGpuContext
    property alias  cfg_MirrorScene:         settingPage.cfg_MirrorScene
    property alias  cfg_SpanScreens:         settingPage.cfg_SpanScreens
    property alias  cfg_Speed:               settingPage.cfg_Speed
    property alias  cfg_MuteAudio:           settingPage.cfg_MuteAudio
    property alias  cfg_MouseInput:          settingPage.cfg_MouseInput
    property alias  cfg_ResumeTime:          settingPage.cfg_ResumeTime
    property alias  cfg_SwitchTimer:         settingPage.cfg_SwitchTimer
    property alias  cfg_RandomizeWallpaper:  settingPage.cfg_RandomizeWallpaper
    property alias  cfg_NoRandomWhilePaused: settingPage.cfg_NoRandomWhilePaused
    property alias  cfg_GlobalMode:          settingPage.cfg_GlobalMode
    property alias  cfg_PauseFilterByScreen: settingPage.cfg_PauseFilterByScreen
    property alias  cfg_PauseOnBatPower:     settingPage.cfg_PauseOnBatPower
    property alias  cfg_PauseBatPercent:     settingPage.cfg_PauseBatPercent
    property alias  cfg_PauseOnGamemode:     settingPage.cfg_PauseOnGamemode
    property int    cfg_DisplayMode
    property int    cfg_PauseMode
    property int    cfg_VideoBackend

    property int    cfg_PerOptChanged: 0
    signal configurationChanged

    // Themed playlists. The list lives in the shared global config; edits are kept
    // here and saved on Apply, except Play and Stop, which act right away.
    property var  playlists: []
    property bool playlistsDirty: false
    function setPlaylists(list) {
        playlists = list;
        playlistsDirty = true;
        if (cfg_ActivePlaylist && !Playlists.find(list, cfg_ActivePlaylist))
            cfg_ActivePlaylist = "";
        configurationChanged();
    }
    // The running wallpaper needs both the playlists and the active id, so both are
    // saved now. The saved mode applies (what the wallpaper runs with), not a
    // pending Global Mode switch, which Apply handles as usual.
    function setActivePlaylist(id) {
        const batch = playlistsDirty ? { "Playlists": playlists } : {};
        const shared = globalCfg.enabled;
        if (shared)
            batch["ActivePlaylist"] = id;
        if (!globalCfg.setBatch(batch))
            return false;
        playlistsDirty = false;
        if (!shared && wallpaperConfiguration)
            wallpaperConfiguration.ActivePlaylist = id;
        cfg_ActivePlaylist = id;
        syncBus.broadcastGlobalChanged();
        return true;
    }
    // Opens the Wallpapers tab with clicks adding to (or removing from) a playlist.
    function pickWallpapers(playlistId) {
        wallpaperPage.editPlaylistId = playlistId;
        bar.currentIndex = 0;
    }

    // The wallpaper on screen right now: a playlist or the randomizer may change it
    // while this dialog is open. In Global Mode it lives in the shared config.
    property int globalRev: 0
    function liveValue(key) {
        globalRev;
        if (globalCfg.enabled) return String(globalCfg.get(key, ""));
        return wallpaperConfiguration ? String(wallpaperConfiguration[key] || "") : "";
    }
    readonly property string liveWallpaperSource: liveValue("WallpaperSource")
    readonly property string liveWorkshopId: liveValue("WallpaperWorkShopId")
    // Until the user picks a wallpaper here, the dialog follows the one on screen:
    // its options then apply to what is showing, and Apply never writes an older
    // wallpaper back over the one a playlist moved on to.
    readonly property bool wallpaperPickedHere: cfg_WallpaperSource !== initialWallpaperSource
        || cfg_WallpaperWorkShopId !== initialWallpaperWorkShopId
    onLiveWallpaperSourceChanged: followLiveWallpaper()
    onLiveWorkshopIdChanged: followLiveWallpaper()
    function followLiveWallpaper() {
        if (wallpaperPickedHere || !liveWallpaperSource || !liveWorkshopId) return;
        if (liveWorkshopId === cfg_WallpaperWorkShopId && liveWallpaperSource === cfg_WallpaperSource) return;
        initialWallpaperSource = liveWallpaperSource;
        initialWallpaperWorkShopId = liveWorkshopId;
        cfg_WallpaperSource = liveWallpaperSource;
        cfg_WallpaperWorkShopId = liveWorkshopId;
        wallpaperPage.showWallpaper(liveWorkshopId);
    }
    // Per-wallpaper options are written as soon as they change; this tells the
    // running wallpaper to re-read them. The live value and cfg_ move together,
    // so the change neither waits for nor needs Apply.
    function notifyWallpaperOptions() {
        const live = wallpaperConfiguration ? Number(wallpaperConfiguration.PerOptChanged) || 0 : 0;
        const next = Math.max(cfg_PerOptChanged, live) + 1;
        if (wallpaperConfiguration)
            wallpaperConfiguration.PerOptChanged = next;
        cfg_PerOptChanged = next;
    }
    // Asks for a name and creates a playlist holding items; calls done(id).
    function promptNewPlaylist(items, done) {
        newPlaylistDialog.items = items || [];
        newPlaylistDialog.done = done || null;
        newPlaylistName.text = "";
        newPlaylistDialog.open();
        newPlaylistName.forceActiveFocus();
    }
    Dialog {
        id: newPlaylistDialog
        property var items: []
        property var done: null
        title: "New playlist"
        modal: true
        x: (root.width - width) / 2
        y: (root.height - height) / 3
        standardButtons: Dialog.Ok | Dialog.Cancel
        TextField {
            id: newPlaylistName
            implicitWidth: 280
            placeholderText: "Name, e.g. Space, Rain, Anime…"
            onAccepted: newPlaylistDialog.accept()
        }
        onAccepted: {
            const created = Playlists.create(root.playlists, newPlaylistName.text, items);
            root.setPlaylists(created.playlists);
            if (done) done(created.id);
        }
    }

    //property alias  cfg_UseMpv
    //property string cfg_BackgroundColor: "black"
    //property alias  cfg_FilterMode: wallpaperPage.cfg_FilterMode

    property string cfg_CustomConf
    property var customConf: {
        customConf = Common.loadCustomConf(cfg_CustomConf);
    }

    property var iconSizes: {
        if(PlasmaCore.Units) {
            iconSizes = PlasmaCore.Units.iconSizes;
        } else {
            iconSizes = {
                large: 48
            }
        }
    }
    // property var themeWidth: {
    //     if(PlasmaCore.Theme && PlasmaCore.Theme.mSize) {
    //         themeWidth = PlasmaCore.Theme.mSize(theme.defaultFont).width;
    //     } else if(theme) {
    //         themeWidth = theme.mSize(theme.defaultFont).width;
    //     } else {
    //         themeWidth = font.pixelSize;
    //     }
    // }

    property var libcheck: ({
        wallpaper: Common.checklib_wallpaper(root),
        qtwebchannel: Common.checklib_webchannel(root)
    })


                    
    property var plugin_info: {
        if(!libcheck.wallpaper) {
            plugin_info = {
                version: "-",
                cache_path: null
            }
        } else {
            plugin_info = Qt.createQmlObject(`
                import QtQuick 2.0;
                import com.github.catsout.wallpaperEngineKde 1.2
                PluginInfo {}
            `, this);
        }
    }

    property var pyext: {
        // FileHelper-based Pyext (no Python/WebSocket dependency)
        pyext = Qt.createQmlObject(`
            import QtQuick 2.0;
            Pyext {}
        `, this);
    }

    // Steam libraries found on this machine, see FileHelper::detectSteam
    property var steamDetect: pyext.detect_steam(cfg_SteamLibraryPath)

    // Global Mode: on Apply, push the shared keys into ~/.config/wekde/global.json
    // and wake the running wallpaper(s) (the config dialog may be another process).
    GlobalConfig {
        id: globalCfg
        onChanged: root.globalRev++
        onPersistenceFailed: function(error) {
            pyext.notifySaveError("Shared wallpaper settings could not be saved. Previous settings were kept.");
            globalSaveError.reason = error;
            globalSaveError.open();
        }
    }
    Dialog {
        id: globalSaveError
        property string reason: ""
        title: "Cannot update shared wallpaper settings"
        modal: true
        standardButtons: Dialog.Ok
        Label {
            text: "The previous settings were kept.\n" + globalSaveError.reason
            wrapMode: Text.Wrap
        }
    }
    WallpaperSyncBus {
        id: syncBus
    }
    // Wallpaper selection as it was when the dialog opened; used so that pressing
    // Apply for an unrelated setting in Global Mode doesn't push this screen's
    // (possibly stale) per-screen wallpaper back into the shared global config.
    property string initialWallpaperSource
    property string initialWallpaperWorkShopId
    property bool initialMuteAllWallpapers
    property bool initialGlobalMode
    property string initialGlobalFollowSteamUser
    property var pendingGlobalFollowSteamUser: undefined
    Component.onCompleted: {
        initialWallpaperSource = cfg_WallpaperSource;
        initialWallpaperWorkShopId = cfg_WallpaperWorkShopId;
        initialMuteAllWallpapers = globalCfg.get("MuteAllWallpapers", false);
        settingPage.muteAllWallpapers = initialMuteAllWallpapers;
        initialGlobalMode = globalCfg.enabled;
        initialGlobalFollowSteamUser = globalCfg.get("FollowSteamUser", "");
        playlists = Playlists.normalize(globalCfg.get("Playlists", []));
        if(globalCfg.enabled)
            cfg_ActivePlaylist = globalCfg.get("ActivePlaylist", cfg_ActivePlaylist);
        // in Global Mode the wallpaper on screen comes from the shared config
        followLiveWallpaper();
        if(globalCfg.enabled)
            cfg_SpanScreens = globalCfg.get("SpanScreens", cfg_SpanScreens);
        // Seed the library from detection, the folder button stays an override.
        // Filling the value keeps every "is it configured" test below correct.
        if(!cfg_SteamLibraryPath && steamDetect.library)
            cfg_SteamLibraryPath = steamDetect.library;
    }

    function saveConfig() {
        wallpaperPage.saveConfig();
        const batch = {};
        if (cfg_GlobalMode !== initialGlobalMode)
            batch["enabled"] = cfg_GlobalMode;
        if (settingPage.muteAllWallpapers !== initialMuteAllWallpapers)
            batch["MuteAllWallpapers"] = settingPage.muteAllWallpapers;
        if (playlistsDirty)
            batch["Playlists"] = playlists;
        if(cfg_GlobalMode) {
            Object.assign(batch, {
                "RandomizeWallpaper":  cfg_RandomizeWallpaper,
                "SwitchTimer":         cfg_SwitchTimer,
                "NoRandomWhilePaused": cfg_NoRandomWhilePaused,
                "FilterStr":           cfg_FilterStr,
                "SortMode":            cfg_SortMode,
                "SpanScreens":         cfg_SpanScreens,
                "ActivePlaylist":      cfg_ActivePlaylist
            });
            if (!initialGlobalMode || settingPage.followSteamUser !== initialGlobalFollowSteamUser)
                batch["FollowSteamUser"] = settingPage.followSteamUser;
            // Only sync the wallpaper itself if the user actually changed the
            // selection this session, so we never overwrite the shared wallpaper
            // with a stale per-screen value.
            if(cfg_WallpaperSource !== initialWallpaperSource
                || cfg_WallpaperWorkShopId !== initialWallpaperWorkShopId) {
                batch["WallpaperSource"] = cfg_WallpaperSource;
                batch["WallpaperWorkShopId"] = cfg_WallpaperWorkShopId;
            }
        }
        if(globalCfg.setBatch(batch)) {
            initialWallpaperSource = cfg_WallpaperSource;
            initialWallpaperWorkShopId = cfg_WallpaperWorkShopId;
            initialMuteAllWallpapers = settingPage.muteAllWallpapers;
            playlistsDirty = false;
            initialGlobalMode = cfg_GlobalMode;
            initialGlobalFollowSteamUser = globalCfg.get("FollowSteamUser", "");
            pendingGlobalFollowSteamUser = undefined;
            syncBus.broadcastGlobalChanged();
        }
    }

    WallpaperListModel {
        id: wpListModel
        // Detection already resolved and deduplicated every library; the
        // string-built dirs are the fallback for a tree it does not know.
        workshopDirs: steamDetect.projectDirs.length
            ? steamDetect.projectDirs
            : Common.getProjectDirs(cfg_SteamLibraryPath)
        globalConfigPath: steamDetect.globalConfig || Common.getGlobalConfigPath(cfg_SteamLibraryPath)
        filterStr: cfg_FilterStr
        sortMode: cfg_SortMode
        initItemOp: (item) => {
            if(!root.customConf) return;
            item.favor = root.customConf.favor.has(item.workshopid);
        }
        enabled: Boolean(cfg_SteamLibraryPath)
        readfile: pyext.readfile
    }

    Component.onDestruction: {
        if(this.pyext) this.pyext.destroy();
    }

    function saveCustomConf() {
        cfg_CustomConf = Common.prepareCustomConf(this.customConf);
    }


    // Content
    PlasmaComponents.TabBar {
        id: bar
        implicitWidth: font.pixelSize*8 * 4
        PlasmaComponents.TabButton {
            text: "Wallpapers"
        }
        PlasmaComponents.TabButton {
            text: "Playlists"
        }
        PlasmaComponents.TabButton {
            text: "Settings"
        }
        PlasmaComponents.TabButton {
            text: "About"
        }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: bar.currentIndex

        WallpaperPage {
            id: wallpaperPage
        }

        PlaylistPage {
            id: playlistPage
        }

        SettingPage {
            id: settingPage
            steamPaths: root.cfg_GlobalMode ? pyext.detect_steam("") : root.steamDetect
            followSteamUser: {
                if (!root.cfg_GlobalMode) return root.cfg_FollowSteamUser;
                if (root.pendingGlobalFollowSteamUser !== undefined)
                    return root.pendingGlobalFollowSteamUser;
                return root.initialGlobalMode ? root.initialGlobalFollowSteamUser
                                              : root.cfg_FollowSteamUser;
            }
            onFollowSteamUserEdited: key => {
                if (root.cfg_GlobalMode)
                    root.pendingGlobalFollowSteamUser = key;
                else
                    root.cfg_FollowSteamUser = key;
                root.configurationChanged();
            }
            onMuteAllWallpapersEdited: root.configurationChanged()
            onSharedModeEdited: root.configurationChanged()
        }

        AboutPage {}
    }
}
