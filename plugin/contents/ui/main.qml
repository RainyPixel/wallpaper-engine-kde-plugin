import QtQuick
import com.github.catsout.wallpaperEngineKde
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "js/playlists.mjs" as Playlists

WallpaperItem {
Rectangle {
    id: background
    anchors.fill: parent
    clip: true
    color: wallpaper.configuration.BackgroundColor
    
    // Steam libraries found on this machine, see FileHelper::detectSteam
    property var steamDetect: pyext.detect_steam(wallpaper.configuration.SteamLibraryPath)
    property string steamlibrary: {
        const path = wallpaper.configuration.SteamLibraryPath || steamDetect.library;
        return Common.localFileUrl(path);
    }
    // SceneBackend reads assets as a QUrl and QUrl::toLocalFile() is empty for
    // a scheme-less one, so the detected native path has to be resolved too.
    property string steamAssets: followedSelection.assets
        || (steamDetect.assets ? Common.localFileUrl(steamDetect.assets)
                               : Common.getAssetsPath(steamlibrary))
    // Global Mode: shared config (wallpaper choice + randomization) lives in
    // ~/.config/wekde/global.json instead of per-screen KConfig. globalRev is
    // bumped on every global change to re-evaluate the resolver bindings below.
    property int    globalRev: 0
    function effCfg(key, fallback) {
        background.globalRev;
        return globalCfg.enabled ? globalCfg.get(key, fallback) : fallback;
    }

    readonly property string followSteamUser: globalCfg.enabled
        ? effCfg("FollowSteamUser", "")
        : wallpaper.configuration.FollowSteamUser
    readonly property var followedSelection: followSteamUser ? follower.selection : ({})
    readonly property var followSteamPaths: globalCfg.enabled && followSteamUser
        ? pyext.detect_steam("") : steamDetect
    property string source: followedSelection.source
        || Qt.resolvedUrl(effCfg("WallpaperSource", wallpaper.configuration.WallpaperSource)).toString()

    property string filterStr: effCfg("FilterStr", wallpaper.configuration.FilterStr)

    property int    videoBackend: wallpaper.configuration.VideoBackend
    property int    switchTimer: effCfg("SwitchTimer", wallpaper.configuration.SwitchTimer)
    property int    fps: wallpaper.configuration.Fps
    property bool   cacheScenePasses: wallpaper.configuration.SceneCachePasses
    property bool   shareGpuContext: wallpaper.configuration.ShareGpuContext
    property bool   mirrorScene: wallpaper.configuration.MirrorScene
    property bool   spanScreens: effCfg("SpanScreens", wallpaper.configuration.SpanScreens)

    property bool   randomizeWallpaper: !followSteamUser && !activePlaylist
        && effCfg("RandomizeWallpaper", wallpaper.configuration.RandomizeWallpaper)

    // Themed playlists: the list is shared by every screen through the global
    // config, each screen (or Global Mode) picks which one plays. A playing
    // playlist replaces the randomizer; following Wallpaper Engine wins over both.
    readonly property var playlists: {
        background.globalRev;
        return Playlists.normalize(globalCfg.get("Playlists", []));
    }
    readonly property string activePlaylistId: followSteamUser ? ""
        : effCfg("ActivePlaylist", wallpaper.configuration.ActivePlaylist)
    readonly property var activePlaylist: Playlists.find(playlists, activePlaylistId)
    // shuffle round state, kept in memory only
    property var playlistPlayed: []
    property bool   noRandomWhilePaused: effCfg("NoRandomWhilePaused", wallpaper.configuration.NoRandomWhilePaused)
    property bool   mouseInput: wallpaper.configuration.MouseInput
    property bool   mpvStats: wallpaper.configuration.MpvStats
    property string mpvHwdec: wallpaper.configuration.MpvHwdec

    property bool   pauseOnBatPower: wallpaper.configuration.PauseOnBatPower
    property int    pauseBatPercent: wallpaper.configuration.PauseBatPercent

    
    property var curOpt: ({})
    property string workshopid: {
        const wid = followedSelection.workshopId
            || effCfg("WallpaperWorkShopId", wallpaper.configuration.WallpaperWorkShopId);
        pyext.read_wallpaper_config(wid).then(res => {
            if (background.workshopid === wid) background.curOpt = res;
        }).catch(error => console.error(error));
        return wid;
    }
    function get_opt_value(key, def) {
        if(curOpt.hasOwnProperty(key))
            return curOpt[key];
        return def;
    }

    // Update all derived properties when curOpt changes
    onCurOptChanged: {
        console.log("main.qml onCurOptChanged, curOpt:", JSON.stringify(curOpt));
        displayMode = get_opt_value('display_mode', wallpaper.configuration.DisplayMode);
        volume = get_opt_value('volume', wallpaper.configuration.Volume);
        speed = get_opt_value('speed', wallpaper.configuration.Speed);
        const userProps = curOpt['user_props'];
        userPropsJson = userProps ? JSON.stringify(userProps) : "";
        console.log("main.qml updated: displayMode=", displayMode, "speed=", speed, "userPropsJson=", userPropsJson);
    }

    property int    displayMode: get_opt_value('display_mode', wallpaper.configuration.DisplayMode)
    readonly property bool mute: {
        background.globalRev;
        return globalCfg.get("MuteAllWallpapers", false) === true
            || get_opt_value('mute_audio', wallpaper.configuration.MuteAudio);
    }
    property int    volume: get_opt_value('volume', wallpaper.configuration.Volume)
    property real   speed: get_opt_value('speed', wallpaper.configuration.Speed)
    // User properties for scene wallpapers (JSON string format)
    property string userPropsJson: ""

    // Reactive bindings for configuration changes
    Connections {
        target: wallpaper.configuration
        function onDisplayModeChanged() {
            background.displayMode = background.get_opt_value('display_mode', wallpaper.configuration.DisplayMode);
        }
        function onVolumeChanged() {
            background.volume = background.get_opt_value('volume', wallpaper.configuration.Volume);
        }
        function onSpeedChanged() {
            background.speed = background.get_opt_value('speed', wallpaper.configuration.Speed);
        }
    }

    property int    perOptChanged: wallpaper.configuration.PerOptChanged
    onPerOptChangedChanged: {
        console.log("main.qml onPerOptChangedChanged, perOptChanged:", perOptChanged, "workshopid:", workshopid);
        const wid = workshopid;
        pyext.read_wallpaper_config(wid).then((res) => {
            console.log("main.qml read_wallpaper_config result:", JSON.stringify(res));
            if (background.workshopid === wid) background.curOpt = res;
        }).catch(error => console.error(error));
    }

    property bool   pauseOnGamemode: wallpaper.configuration.PauseOnGamemode

    // auto pause
    property bool   ok: !ttyMonitor.sleeping && !windowModel.reqPause && !powerSource.reqPause && !(gamemodeLoader.item ? gamemodeLoader.item.reqPause : false)

    // login1 PrepareForSleep is independent of the other pause reasons.
    TTYSwitchMonitor {
        id: ttyMonitor
    }

    Loader {
        id: gamemodeLoader
        active: background.pauseOnGamemode

        sourceComponent: Component {
            GamemodeMonitor {}
        }
    }

    property string nowBackend: ""

    property var mouseHooker
    property bool hasLib: Common.checklib_wallpaper(background)

    property var customConf: Common.loadCustomConf(wallpaper.configuration.CustomConf)

    property string wallpaperPath
    property string wallpaperType

    signal sig_backendFirstFrame(string backname)
    function onBackendFirstFrame(backname) {
        console.error(`backend ${backname} first frame`);
        if (wallpaper.hasOwnProperty('accentColor'))
            wallpaper.accentColorChanged();
    }

    // QtObject.destroy() deletes at the end of the event loop. Clear the target
    // before destroy(), then drop the property, or the grabber keeps forwarding.
    // Turning mouse input off also recenters. Teardown uses this drop and does not.
    function dropMouseHook() {
        if(!mouseHooker)
            return;
        mouseHooker.target = null;
        mouseHooker.destroy();
        mouseHooker = null;
    }

    Component.onDestruction: {
        dropMouseHook();
    }

    function applySource() {
        const { path, type } = Common.unpackWallpaperSource(source);
        const path_changed = background.wallpaperPath !== path;
        const type_changed = background.wallpaperType !== type;
        const is_infobackend = background.nowBackend === "InfoShow";
        const assets_changed = type === "scene" && backendLoader.item
            && backendLoader.item.assets !== background.steamAssets;

        if(type_changed) wallpaperType = type;
        if(path_changed) wallpaperPath = path;

        if(type_changed || assets_changed || is_infobackend || !source) {
            loadBackend();
        } else if(path_changed) {
            backendLoader.item.source = path;
        }

        sourceCallback();
    }

    function getWorkshopIDPath() {
        if (followedSelection.projectDirectory) return followedSelection.projectDirectory;
        return Common.getProjectDirectory(wallpaperPath, workshopid,
            steamDetect.projectDirs.length ? steamDetect.projectDirs : Common.getProjectDirs(steamlibrary));
    }

    onMouseInputChanged: {
        if(this.mouseInput) {
            hookTimer.start();
        } else {
            dropMouseHook();
            // The scene keeps the last pointer. Centre it so camera parallax
            // eases back instead of staying at the offset where input was cut.
            if(backendLoader.item && backendLoader.item.resetPointer)
                backendLoader.item.resetPointer();
        }
    }

    Timer {
        id: hookTimer
        running: true
        repeat: false
        interval: 2000
        property int tryTimes: 0
        onTriggered: {
            tryTimes++;
            if(tryTimes >= 10 || !background.hasLib || !background.mouseInput) return;
            if(background.mouseHooker) return;
            background.hookMouse();
        }
        Component.onCompleted: {
            background.hookMouse.connect(background.hookMouseSlot);
        }
    }
    signal hookMouse
    function hookMouseSlot() {
        if(!background.doHookMouse()) {
            hookTimer.start();
        } else {
            hookTimer.tryTimes = 0;
        }
    }
    function doHookMouse() {
        if(background.Window) {
            const screenArea = Common.findItem(Window.contentItem, "MouseEventListener");
            if(screenArea === null)
                return false;
            const screenGrid = Common.findItem(screenArea, "QQuickGridView");
            if(screenGrid === null)
                return false;
            console.error(screenGrid);
            dropMouseHook();
            background.mouseHooker = Qt.createQmlObject(`import QtQuick 2.12;
                    import com.github.catsout.wallpaperEngineKde 1.2
                    MouseGrabber {
                        z: -1
                        anchors.fill: parent
                    }
            `, screenGrid);
            return true;
       }
       return false;
    }

    WindowModel {
        id: windowModel
        screenGeometry: wallpaper.parent.screenGeometry
        filterByScreen: wallpaper.configuration.PauseFilterByScreen
        modePlay: wallpaper.configuration.PauseMode
        resumeTime: wallpaper.configuration.ResumeTime
    }

    PowerSource {
        id: powerSource
        readonly property bool reqPause: {
            (background.pauseOnBatPower && (st_battery_state == 'NoCharge' || st_battery_state == 'Discharging')) ||
            (background.pauseBatPercent !== 0 && st_battery_has && st_battery_percent < background.pauseBatPercent)
        }
    }

    Pyext {
        id: pyext
    }
    WallpaperEngineFollower {
        id: follower
        property var inputs: [background.followSteamPaths, background.followSteamUser]
        onInputsChanged: configure(inputs[0] || {}, inputs[1], false)
    }
    WallpaperListModel {
        id: wpListModel
        enabled: background.randomizeWallpaper || Boolean(background.activePlaylist)
        onModelRefreshed: background.startPlaylistIfPending()
        // Detection already resolved and deduplicated every library; the
        // string-built dirs are the fallback for a tree it does not know.
        workshopDirs: background.steamDetect.projectDirs.length
            ? background.steamDetect.projectDirs
            : Common.getProjectDirs(background.steamlibrary)
        globalConfigPath: background.steamDetect.globalConfig
            || Common.getGlobalConfigPath(background.steamlibrary)
        filterStr: background.filterStr
        initItemOp: (item) => {
            if(!background.customConf) return;
            item.favor = background.customConf.favor.has(item.workshopid);
        }
        readfile: pyext.readfile

        function applyWallpaperBySource(source, workshopid) {
            wallpaper.configuration.WallpaperWorkShopId = workshopid;
            wallpaper.configuration.WallpaperSource = source;
        }
        function changeWallpaper(index) {
            if(this.model.count === 0) return;
            const model = this.model.get(index);
            this.applyWallpaperBySource(Common.packWallpaperSource(model), model.workshopid);
        }
    }

    GlobalConfig {
        id: globalCfg
    }
    Connections {
        target: globalCfg
        function onPersistenceFailed(error) { console.error("Cannot update shared wallpaper settings:", error); }
        function onChanged(key, value) { background.globalRev++; }
        function onEnabledChanged()    { background.globalRev++; }
    }
    // wakes this renderer when the config dialog (possibly another process)
    // writes the global config
    WallpaperSyncBus {
        id: syncBus
        onGlobalConfigChanged: globalCfg.reload()
    }
    Timer {
        id: randomizeTimer
        running: background.randomizeWallpaper
        interval: background.switchTimer * 1000 * 60
        repeat: true
        onTriggered: {
            if(!background.randomizeWallpaper) return;
            if(background.noRandomWhilePaused && !background.ok) return;
            // in Global Mode only the primary screen picks; the choice is
            // shared via the global config so all screens apply the same one
            if(globalCfg.enabled && !syncBus.isPrimary) return;
            if(wpListModel.model.count === 0) return;

            const i = Math.floor(Math.random() * wpListModel.model.count);
            background.applyChoice(wpListModel.model.get(i));
        }
    }

    function applyChoice(model) {
        const source = Common.packWallpaperSource(model);
        if(globalCfg.enabled)
            globalCfg.setBatch({ "WallpaperSource": source, "WallpaperWorkShopId": model.workshopid });
        else
            wpListModel.applyWallpaperBySource(source, model.workshopid);
    }

    // Shows the next playlist wallpaper. With keepCurrent (the playlist just
    // started) the current wallpaper stays if it belongs to the playlist, so a
    // restart doesn't skip ahead. A wallpaper picked by hand stays up until the
    // next interval; in-order playback then resumes after the last playlist item.
    function playlistStep(keepCurrent) {
        const playlist = background.activePlaylist;
        if(!playlist) return;
        if(!keepCurrent && background.noRandomWhilePaused && !background.ok) return;
        if(globalCfg.enabled && !syncBus.isPrimary) return;
        const current = background.workshopid;
        const available = id => Boolean(wpListModel.findByWorkshopId(id));
        if(keepCurrent && playlist.items.includes(current) && available(current)) return;
        const from = playlist.items.includes(current) ? current : background.playlistCursor;
        const pick = Playlists.next(playlist, from, available, background.playlistPlayed);
        background.playlistPlayed = pick.played;
        if(!pick.id) return;
        background.playlistCursor = pick.id;
        if(pick.id !== current)
            background.applyChoice(wpListModel.findByWorkshopId(pick.id));
    }
    // The id (per-screen KConfig) and the list (global config) can arrive in either
    // order, so this follows the resolved playlist. It changes only when a playlist
    // starts or stops: edits and rescans never override a wallpaper the user picked.
    readonly property string playingPlaylistId: activePlaylist ? activePlaylist.id : ""
    property string playlistCursor: ""
    property bool   playlistStartPending: false
    // Component.onCompleted calls this too, because change handlers skip the
    // initial value: a playlist that was already active must start after login.
    onPlayingPlaylistIdChanged: startPlaylist()
    function startPlaylist() {
        background.playlistPlayed = [];
        background.playlistCursor = "";
        background.playlistStartPending = Boolean(background.playingPlaylistId);
        background.startPlaylistIfPending();
    }
    // At login, a playlist that doesn't contain the saved wallpaper replaces it as
    // soon as the wallpaper scan is done, so the saved one isn't loaded first.
    // The timer still loads it if the scan stalls.
    Timer {
        id: deferredFirstLoad
        interval: 5000
        onTriggered: background.applySource()
    }
    function startPlaylistIfPending() {
        if(!background.playlistStartPending) return;
        if(wpListModel.countNoFilter === 0) return; // wait for the wallpaper scan
        background.playlistStartPending = false;
        background.playlistStep(true);
        if(deferredFirstLoad.running) {
            deferredFirstLoad.stop();
            Qt.callLater(background.applySource); // after the pick reaches the config
        }
    }
    // A wallpaper picked by hand while a playlist plays gets a full interval.
    onWorkshopidChanged: {
        if(background.activePlaylist && background.workshopid
                && background.workshopid !== background.playlistCursor) {
            playlistTimer.restart();
        }
    }
    Timer {
        id: playlistTimer
        running: Boolean(background.activePlaylist)
        interval: (background.activePlaylist ? background.activePlaylist.interval
                                             : Playlists.DefaultInterval) * 60 * 1000
        repeat: true
        onTriggered: {
            if(wpListModel.countNoFilter > 0) background.playlistStep(false);
        }
    }

    // lauch pause time to avoid freezing
    Timer {
        id: lauchPauseTimer
        running: false
        repeat: false
        interval: 300
        onTriggered: {
            backendLoader.item.pause();
            playTimer.start();
        }
    }
    Timer{
        id: playTimer
        running: false
        repeat: false
        interval: 5000
        onTriggered: { background.autoPause(); }
    }
    // lauch pause end

    // As always autoplay for refresh lastframe, sourceChange need autoPause
    // need a time for delay, which is needed for refresh
    function sourceCallback() {
        sourcePauseTimer.start();   
    }
    Timer {
        id: sourcePauseTimer
        running: false
        repeat: false
        interval: 200
        onTriggered: background.autoPause();
    }
    // main  
    Item { 
        id: backendLoader
        // Qt screen geometry and item geometry both use device-independent pixels.
        readonly property rect desktop: Common.desktopGeometry(Qt.application.screens)
        readonly property bool spanning: background.spanScreens && desktop.width > 0 && desktop.height > 0
        x: spanning ? desktop.x - Screen.virtualX : 0
        y: spanning ? desktop.y - Screen.virtualY : 0
        width: spanning ? desktop.width : parent.width
        height: spanning ? desktop.height : parent.height
        property var item: null

        signal loaded

        Component.onCompleted: {
            if(background.hasLib) {
                this.loaded.connect(this.changeMouseTarget);
                background.mouseHookerChanged.connect(this.changeMouseTarget);
            }
        }
        Component.onDestruction: {
            if(this.item) this.item.destroy();
        }
        function load(url, properties) {
            const com = Qt.createComponent(url);
            if(com.status === Component.Ready) {
                if(this.item) this.item.destroy(100);
                this.item = null;
                try {
                    this.item = com.createObject(this, properties);
                } catch(e) {
                    this.loadInfoShow(e);
                    return;
                }
                this.loaded();
            } else if(com.status == Component.Error) {
                this.loadInfoShow(com.errorString());
            }
        }
        function loadInfoShow(info) {
            this.load("backend/InfoShow.qml", {
                wid: background.workshopid,
                type: background.wallpaperType,
                info: info
            });
        }
        function changeMouseTarget() {
           if(backendLoader.item && background.mouseHooker) {
                let re = backendLoader.item.getMouseTarget();
                if(!re)
                    re = null;
                background.mouseHooker.target = re;
           }
        }
    }

    function recreateScene(scene) {
        if (backendLoader.item === scene) loadBackend();
    }

    function loadBackend() {
        let qmlsource = "";
        let properties = {};

    
        // check source
        if(!background.source) {
            backendLoader.loadInfoShow("Source is empty. The config may be broken.");
            return;
        }
        // choose backend
        switch (background.wallpaperType) {
            case 'video':
                if(background.videoBackend == Common.VideoBackend.Mpv && background.hasLib)
                    qmlsource = "backend/Mpv.qml";
                else qmlsource = "backend/QtMultimedia.qml";
                properties = {};
                break;
            case 'web':
                qmlsource = "backend/QtWebView.qml";
                properties = {readfile: pyext.readfile};
                break;
            case 'scene':
                if(background.hasLib) {
                    qmlsource = "backend/Scene.qml";
                    properties = {"assets": background.steamAssets};
                } else {
                    backendLoader.loadInfoShow("Plugin lib not found. To support scene, please compile and install it.");
                    return; 
                }
                break;
            default:
                backendLoader.loadInfoShow("Not supported wallpaper type");
                return; 
        }
        properties['source'] = background.wallpaperPath;
        console.error("load backend: "+qmlsource);
        backendLoader.load(qmlsource, properties);
        sourceCallback();
    }
   
    function autoPause() {
        if (!backendLoader.item) return;
        background.ok
            ? backendLoader.item.play()
            : backendLoader.item.pause();
    }

    Component.onCompleted: {
        // load first backend, unless an active playlist is about to replace it
        const playlist = background.activePlaylist;
        if(playlist && playlist.items.length > 0 && !playlist.items.includes(background.workshopid))
            deferredFirstLoad.start();
        else
            applySource();

        // background signal connect
        background.videoBackendChanged.connect(loadBackend);
        background.okChanged.connect(autoPause);
        const scheduleSourceChange = () => Qt.callLater(background.applySource);
        background.sourceChanged.connect(scheduleSourceChange);
        background.steamAssetsChanged.connect(scheduleSourceChange);

        lauchPauseTimer.start();
        startPlaylist();
    }
}
}
