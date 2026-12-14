# Wallpaper Engine for KDE (Plasma 6)

A wallpaper plugin integrating [Wallpaper Engine](https://store.steampowered.com/app/431960/Wallpaper_Engine) into KDE Plasma wallpaper settings.

- **Native file operations** — C++, no Python
- **KDE 6.5+ theme reactivity** — UI stays visible when switching between light and dark themes
- **Plasma 6 / Qt 6**
- **Span Across Screens** — show each screen's part of one desktop-sized wallpaper

In **Settings**, **Mute all wallpapers** controls audio on every screen. Turning it
off restores each wallpaper's audio settings.

**Follow Wallpaper Engine** lets you pick a detected Wallpaper Engine
profile. After Apply, the plugin follows that profile's saved selection when the
wallpaper is available in a local Steam library. Choose **Off** to return to the
manual wallpaper and its randomization settings. In shared wallpaper mode, the
profile comes from the auto-detected installation for all screens.

**Playlists** group wallpapers by theme. On the **Wallpapers** tab, choose a playlist in the
**Playlist** box (or press **Add wallpapers** on the **Playlists** tab), then click wallpapers to
add or remove them; press **Done** to go back to choosing a wallpaper. On the **Playlists** tab,
choose whether a playlist plays in order or shuffled and how often it changes. **Play** and
**Stop** take effect immediately; other playlist edits are saved with **Apply**. Shuffle shows every
wallpaper once before repeating. A wallpaper you pick yourself while a playlist plays stays for a
full interval. While the settings are open, the **Wallpapers** tab follows the wallpaper the
playlist shows, so its options (such as the display mode) change that wallpaper. Playlists are
shared by all screens, and each screen plays its own (in shared wallpaper mode, one plays
everywhere). The import button copies your Wallpaper Engine playlists. A playing playlist replaces
the randomizer, and **Follow Wallpaper Engine** overrides both. Wallpapers you no longer have
installed are skipped.

## Hyprland and Omarchy

The [`hyprland/`](hyprland/README.md) directory contains a separate host that shows web wallpapers
as a Wayland background on Hyprland without Plasma. It has its own build
(`cmake -B build/hyprland -S hyprland`) and currently supports web wallpapers only; scene and
video wallpapers remain KDE-only for now. The KDE plugin build below is unaffected.

## Install

### Arch Linux (AUR)
```sh
yay -S wallpaper-engine-kde-plugin-git
# or
paru -S wallpaper-engine-kde-plugin-git
```

### Fedora / rpm-ostree / Bazzite (RPM)

A prebuilt RPM from February 2026 is available from
[CaptSilver's releases](https://github.com/CaptSilver/wallpaper-engine-kde-plugin/releases). It predates
the current code, so for the current version build the RPM yourself as described under
[Build RPM package](#build-rpm-package-fedora).

```sh
curl -LO https://github.com/CaptSilver/wallpaper-engine-kde-plugin/releases/download/v1.0/wallpaper-engine-kde-plugin-qt6-0-1.fc43.x86_64.rpm
```

Install:
```sh
# Standard Fedora
sudo dnf install ./wallpaper-engine-kde-plugin-qt6-0-1.fc43.x86_64.rpm

# rpm-ostree / Bazzite
rpm-ostree install ./wallpaper-engine-kde-plugin-qt6-0-1.fc43.x86_64.rpm
```

### Build from source

#### Dependencies

Building the plugin or the standalone scene viewers requires CMake 3.22.1 or later.

Arch:
```sh
sudo pacman -S extra-cmake-modules libplasma gst-libav ninja \
base-devel mpv qt6-declarative qt6-webchannel vulkan-headers cmake lz4 \
freetype2 libpulse
```

Fedora:
```sh
# Add RPM Fusion repos (required for ffmpeg/mpv)
sudo dnf install -y \
    https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
    https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

# Replace ffmpeg-free with full ffmpeg
sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing
sudo dnf install -y ffmpeg-devel --allowerasing

sudo dnf install vulkan-headers plasma-workspace-devel kf6-plasma-devel \
    kf6-kcoreaddons-devel kf6-kconfig-devel kf6-kpackage-devel gstreamer1-libav \
    lz4-devel mpv-libs-devel qt6-qtbase-private-devel libplasma-devel \
    qt6-qtwebchannel-devel cmake extra-cmake-modules \
    freetype-devel pulseaudio-libs-devel
```

#### Build and Install
```sh
# Download source
git clone https://github.com/RainyPixel/wallpaper-engine-kde-plugin.git
cd wallpaper-engine-kde-plugin

# Download submodules
git submodule update --init --force --recursive

# Configure and build
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release
cmake --build build

# Install (system-wide)
sudo cmake --install build

# Restart plasmashell
systemctl --user restart plasma-plasmashell.service
```

To run native, scene parser, shader compiler and QML tests, configure with
`-DBUILD_TESTS=ON`, build, then run `ctest --test-dir build --output-on-failure`.
QML tests additionally need Qt 6.7+ Quick Test, Quick Controls/Layouts and Kirigami
runtime modules.

For native scene source and GPU lifetime tests, also configure with
`-DWEKDE_GPU_TESTS=ON` and run CTest from an OpenGL/Vulkan desktop session.
These tests use local synthetic scenes and do not need Steam assets.

#### Build RPM package (Fedora)

Useful for rpm-ostree/Bazzite systems where layered packages survive updates.

On Bazzite and other rpm-ostree hosts `dnf` and `rpmbuild` do not run directly, so do the build
inside a Fedora toolbox or distrobox of the same release as the host (`rpm -E %fedora` prints it)
and skip the tmpfs mount there. Your home directory is shared with the container, so afterwards
layer the RPM from the host.

```sh
git clone https://github.com/RainyPixel/wallpaper-engine-kde-plugin.git
cd wallpaper-engine-kde-plugin

# Install build dependencies from spec
sudo dnf builddep ./rpm/wek.spec

# Initialise submodules
git submodule update --init --force --recursive

# Use tmpfs for the build directory to avoid slow disk writes
sudo mount -t tmpfs tmpfs ~/rpmbuild/BUILD

# Build the RPM
rpmbuild --define="commit $(git rev-parse HEAD)" \
    --define="reporoot $(pwd)" \
    --define="glslang_ver 11.8.0" \
    --undefine=_disable_source_fetch \
    -ba ./rpm/wek.spec

sudo umount ~/rpmbuild/BUILD
# Install (rpm-ostree example)
rpm-ostree install ~/rpmbuild/RPMS/x86_64/wallpaper-engine-kde-plugin-qt6-*.rpm
```

## Activate in Plasma

After installing via any method:

1. Right-click the desktop → **Configure Desktop and Wallpaper...**
2. Open the **Wallpaper Type** dropdown and select **Wallpaper Engine for KDE**
3. Your subscribed Workshop wallpapers appear in the list — select one and click **Apply**

A wallpaper's own options in the details panel (display mode, audio, speed and its properties) take
effect as soon as you change them, without **Apply**.

The Steam library is detected automatically, including Flatpak and Snap installs and libraries on
other drives. Wallpapers from every library are listed together. Use the folder button on the
Wallpapers tab to override the detected library, for example to pick a second Steam installation.

Enable **Span Across Screens** under Display to lay out a wallpaper over the bounding rectangle
of all screens. Use **Same wallpaper on all screens** and the same Display mode for a continuous
image. Each backend uses the full desktop size; compatible scenes can share rendering with
**Mirror Scene**. The option is off by default.

> **Note:** After an rpm-ostree/Bazzite install you may need to reboot before the plugin starts working. For cmake installs, restarting plasmashell is enough: `systemctl --user restart plasma-plasmashell.service`

If the list stays empty and you copied the plugin into
`~/.local/share/plasma/wallpapers/com.github.catsout.wallpaperEngineKde` at some point, remove that
copy. Plasma prefers it over the installed package, and it stops matching the plugin's native part
as soon as either one is updated.

### Uninstall
1. Remove files listed in `build/install_manifest.txt`
2. `kpackagetool6 -t Plasma/Wallpaper -r com.github.catsout.wallpaperEngineKde`

## Usage
1. *Wallpaper Engine* installed on Steam
2. Subscribe to some wallpapers on the Workshop
3. Open the Wallpapers tab — the Steam library is found automatically
   - If nothing shows up, pick the *steamlibrary* folder with the folder button
   - The *steamlibrary* is the one containing the *steamapps* folder

## Requirements
- KDE Plasma 6
- Qt 6.7+ (requires `QQuickRhiItem`)
- Vulkan 1.1+
- C++20 (GCC 10+)
- [Vulkan driver](https://wiki.archlinux.org/title/Vulkan#Installation) installed (AMD users: use RADV)

## Known Issues
- Some scene wallpapers may **crash** KDE
  - Remove `WallpaperSource` line in `~/.config/plasma-org.kde.plasma.desktop-appletsrc` and restart KDE to fix
- Mouse long press (to enter panel edit mode) is broken on desktop
- Screen Locking is not supported

## Support Status

### Scene (2D)
Supported by Vulkan 1.1. Requires *Wallpaper Engine* installed for assets.

Text layers can use the fonts shipped with a scene or Wallpaper Engine. Audio-reactive
shader uniforms use the default playback device's monitor through PulseAudio or
PipeWire-Pulse when built with libpulse.

The clock, date, audio response and sound button used by Workshop scene 2927820378
use native implementations of its scripts. Other scripted text layers are skipped,
and other scripted scene properties keep their authored fallback values.

### Web
Basic web APIs supported. WebGL may not work properly.

### Video
- **QtMultimedia** (default) — uses GStreamer
- **MPV** — requires plugin lib compilation

Video embedded in a scene's `.tex` file (a "video texture") is decoded with FFmpeg and drawn
as that layer's texture, so the layer keeps its position, effects and draw order and follows
the scene's pause and speed. It needs FFmpeg's development files at build time (installed by
the dependency commands above; CMake reports `Video textures: enabled`). Without them, or for
a video FFmpeg cannot decode, the layer shows a transparent placeholder and the other layers
still render. Ordinary video wallpapers are unaffected.

## Acknowledgments
- [RePKG](https://github.com/notscuffed/repkg)
- All open-source libraries used in this project
