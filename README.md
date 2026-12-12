# wknotify

wknotify opens WaniKani's live review page in a compact desktop card. The default is up to 10 due items every 60 minutes. Each new capped batch samples the live queue at review time. At least one item must already be loaded by WaniKani to start the quiz.

On Wayland compositors with layer shell version 4 or newer, scheduled reviews appear in a lower-right card. Elsewhere on Wayland, a desktop notification opens the review in a regular window. Each scheduled check or manual review reloads the live queue. Clicking the tray replaces even an open batch. Random samples can overlap, and if all due items fit, the batch includes them all.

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

wknotify starts in the tray. If WaniKani redirects the startup check to sign-in, click the desktop notification to sign in inside wknotify. Click to review (or sign in first), or use `--review` even when already running. Right-click for **Sign in** when signed out, **Review now**, **Pause reminders** (until resumed or restarted), **Settings**, and **Quit**. Settings lets you change the interval, batch size and **Sound enabled** (on by default). Turning sound off mutes review audio and asks the desktop to silence reminder notifications. The embedded browser retains session cookies across restarts until WaniKani expires or revokes the session.

**Start wknotify at login** is off by default. Enable it in Settings to start quietly in the tray when you sign in to your Linux desktop. Flatpak uses the desktop background portal, which may ask for confirmation. Native builds use your personal XDG autostart directory and the current executable path. If you move the executable, disable and re-enable the setting.

**Allow retrying incorrect answers** is off by default. When enabled, edit an incorrect answer to try again, or submit the same answer again to count it as a miss. This uses WaniKani’s own retry prompt, without an API key or Open Framework. If the site’s answer checker is unavailable, normal grading applies.

Reminders follow a fixed interval. Ticks during an open review or sign-in are skipped, not queued. For example, with a 10-minute interval, closing a scheduled review after 15 minutes leaves 5 minutes until the next check.

Qt is cross-platform. This release targets Linux Wayland, with other desktop platforms awaiting native builds and testing.

## Checks

```sh
ctest --test-dir build --output-on-failure
```

The adapter test uses Node.js 18 or later. It exercises session sizing against a fixture of WaniKani's review controller. For a live check, sign in, close and restart wknotify, and start a review. Test batches smaller and larger than 10, close a batch and start a fresh one from the tray, and confirm the remaining due items on the WaniKani dashboard. The queue limiter uses WaniKani's internal review controller. A site change can make the adapter fail, in which case the app shows an error on manual review and offers to open WaniKani in the browser.
