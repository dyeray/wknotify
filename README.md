# wknotify

wknotify opens WaniKani's live review page in a compact desktop card every 60 minutes by default. It clicks the native [Wrap Up clock](https://knowledge.wanikani.com/wanikani/review-buttons/) to start a short session of up to 10 items. WaniKani controls ordering, grading and submission. Choose **Shuffled** in WaniKani’s [app settings](https://knowledge.wanikani.com/wanikani/app-settings/) for random ordering.

Reviews appear in a lower-right card. wknotify requires Wayland with layer-shell version 4 or newer and exits on unsupported compositors. Each scheduled check or manual review reloads the review page. Clicking the tray replaces even an open session. Items can repeat across sessions.

## Flatpak (Linux x86_64)

Install wknotify with Flatpak.

```sh
flatpak install --user https://dyeray.github.io/wknotify/wknotify.flatpakref
flatpak run io.github.wknotify
```

Use `flatpak update --user` for updates. Alternatively, download the
`.flatpak` bundle from [Releases](https://github.com/dyeray/wknotify/releases).
Both installers use Flathub for the shared KDE runtime. Use a desktop with tray support.

The package includes Flathub’s [Qt WebEngine BaseApp](https://github.com/flathub/io.qt.qtwebengine.BaseApp)
for sign-in and reviews. It also builds [LayerShellQt](https://invent.kde.org/plasma/layer-shell-qt)
from the KDE release pinned in the manifest to position the floating card on Wayland.

### Publishing (maintainer only)

Authenticate GitHub CLI as a repository administrator with workflow write
access, then run this from the master branch.

```sh
./flatpak/setup-github.sh
```

This configures GitHub Pages for Actions and pushes master.

Every push to master runs tests and builds from source with the KDE 6.11 SDK,
Qt WebEngine BaseApp and LayerShellQt. Each release increments the published
Flatpak version by one. The same integer appears in AppStream, the GitHub
release, the tag and the bundle filename. Builds use a temporary VERSION
file in the runner checkout.

GitHub Pages serves the full Flatpak history. GitHub Releases also keeps
the individual bundles. If publishing fails, rerun the failed workflow
before publishing another release.

## Build and run

### Build with Podman

From the project root, run as your normal user:

```sh
./build.sh
```

The first run creates a Fedora 44 container and installs the build tools
inside it. Subsequent runs reuse that container and the CMake cache. No
custom image build or `sudo` is needed. The script builds in Release mode
and runs CTest. On SELinux systems, the `:Z` mount relabels this checkout
for private container access.

Run the app on your desktop with `./build/podman/wknotify`. The binary is
dynamically linked, so the host still needs compatible runtime libraries
(including Qt 6, Qt WebEngine, Qt Wayland and LayerShellQt). The builder
doesn't bundle them.

### Optional: build a reusable image

To use a prebuilt toolchain across multiple checkouts instead, run:

```sh
podman build -t localhost/wknotify-builder .
podman run --pull=never --rm -v "$PWD:/workspace:Z" localhost/wknotify-builder
```

### Build natively

The Linux build needs a C++17 compiler, CMake, Qt 6.9 or later with Quick, Quick Controls, Widgets, WebEngine Quick, Network and D-Bus, plus the Qt Wayland runtime, LayerShellQt 6.6 or later, and Wayland client development files. Use Qt and Qt WebEngine packages from compatible releases.

For example, on Fedora:

```sh
sudo dnf install gcc-c++ cmake ninja-build qt6-qtbase-devel qt6-qtdeclarative-devel \
  qt6-qtwebengine-devel qt6-qtwayland layer-shell-qt-devel wayland-devel
```

```sh
cmake -S . -B build -G Ninja
cmake --build build
./build/wknotify
```

### Using wknotify

wknotify starts in the tray. If WaniKani redirects the startup check to sign-in, click the desktop notification to sign in inside wknotify. Click to review (or sign in first), or use `--review` even when already running. Right-click for **Sign in** when signed out, **Review now**, **Pause reminders** (until resumed or restarted), **Settings**, and **Quit**. Settings lets you change the interval and **Sound enabled** (on by default). Turning sound off mutes review audio and asks the desktop to silence reminder notifications. The embedded browser retains session cookies across restarts until WaniKani expires or revokes the session.

**Start wknotify at login** is off by default. Enable it in Settings to start quietly in the tray when you sign in to your Linux desktop. Flatpak uses the desktop background portal, which may ask for confirmation. Native builds use your personal XDG autostart directory and the current executable path. If you move the executable, disable and re-enable the setting.

Reminders follow a fixed interval. Ticks during an open review or sign-in are skipped, not queued. For example, with a 10-minute interval, closing a scheduled review after 15 minutes leaves 5 minutes until the next check.

Qt is cross-platform. This release targets Linux Wayland, with other desktop platforms awaiting native builds and testing.

## Checks

```sh
ctest --test-dir build --output-on-failure
```

The adapter test uses Node.js 18 or later and simulates WaniKani’s Wrap Up control. For a live check, start a review and verify the clock shows a remaining count. Finish the session and confirm that the card closes. Try again with fewer than 10 items due. If the site changes its controls, manual reviews can show a preparation error and offer to open WaniKani in the browser.
