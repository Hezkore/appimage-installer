<p align="center">
  <img src="./media/com.hezkore.appimage.installer.svg" alt="AppImage Installer logo" width="128" height="128">
</p>

<h1 align="center">AppImage Installer</h1>
<p align="center">A desktop installer for <a href="https://appimage.org">AppImage</a> files on Linux.<br>
Goes great with <a href="https://github.com/Hezkore/appimage-store">AppImage Store</a>!</p>

<p align="center">
  <a href="https://www.gtk.org">
    <img src="https://img.shields.io/badge/Toolkit-GTK%204-4a86cf" alt="GTK 4">
  </a>
  <a href="https://appimage.org">
    <img src="https://img.shields.io/badge/Platform-Linux-ffbc00" alt="Linux">
  </a>
  <a href="https://www.buymeacoffee.com/hezkore">
    <img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Donate-ffdd00?logo=buymeacoffee&logoColor=white" alt="Donate">
  </a>
</p>

<p align="center">
  <a href="#install"><b>Download Here!</b></a>
</p>

## Why

AppImages come as a single file with no installer.\
To use one you have to make it executable, decide where to keep it, and create a .desktop entry yourself. Updating means downloading a new file and going through the whole process again.

This application handles all of that for you, making every AppImage behave like a normal installed application.

Fast and lightweight.\
Simply double-click an AppImage to install it, and your new application appears in your launcher.\
Right-click any installed application to instantly update or uninstall it.

No fuss, no hassle, just double-click and go.

## How

### Installing an application

When you open an AppImage, the installer reads its embedded metadata and shows you the file path, size, last modified date, architecture, and signature status. Once you confirm, the application is placed under `~/.local/share/appimages/` (by default), and a desktop entry and icon are written into the system so that the application appears in your launcher properly and straight away.

![Installer window](media/demo_install.png)

### The application manager

Opening the application manager shows all your installed AppImages in a searchable list. From here you can launch any application, check for updates, uninstall, or open its settings. The manager also flags problems like missing files, broken launcher entries, or non-executable AppRun files, and offers a way to repair them.

![Application manager](media/demo_manager.png)

### Updates

If an AppImage includes update information the manager can check for and apply updates automatically. If it does not, you can add an update method from the options page. Supported methods are zsync, multiple types of GitHub Releases, AppImageHub through Pling, and direct download URLs.

An optional background service can also check for updates periodically and send a notification when updates are available.

![Options page](media/demo_options.png)

### Storage and Optimization

Each installed application can be kept as a single AppImage file or unpacked into its individual files.\
Keeping the application as a file uses less disk space and works with zsync delta updates. Unpacking it trades those benefits for faster startup time.

You can switch between the two at any time from the application options.

![Optimize storage](media/demo_optimize.png)

## Install

<details open>
<summary>Automatic</summary>
<br>

This downloads the binary to `~/.local/bin/` and asks whether to register it as the default handler for `.AppImage` files and whether to install a systemd timer for background update checks:

```sh
curl -sSL https://raw.githubusercontent.com/Hezkore/appimage-installer/main/install.sh | bash
```

</details>

<details>
<summary>Manual</summary>
<br>

[Download the latest build](https://github.com/Hezkore/appimage-installer/releases/latest) for your architecture, extract it, and place the binary in your path:

```sh
tar xzf AppImage_Installer-*.tar.gz
mv appimage-installer ~/.local/bin/
```

Register it as the default handler for `.AppImage` files:

```sh
appimage-installer --associate
```

Optionally enable the background update service.
`--check-interval` sets the minimum hours between actual network requests, enforced via a local state file.
`--timer-interval` sets how often systemd fires the service to see if a fetch is due:

```sh
appimage-installer --check-interval 24 --auto-update false --systemd-service ~/.config/systemd/user
appimage-installer --timer-interval 4 --systemd-timer ~/.config/systemd/user
systemctl --user daemon-reload
systemctl --user enable --now appimage-installer-update.timer
```

Check the current install state:

```sh
appimage-installer --health
```

</details>

## Building

Requires the D compiler, DUB, GTK 4, and libadwaita. On Debian/Ubuntu:

```sh
sudo apt install libgtk-4-dev libadwaita-1-dev
```

Clone the repository and run the build script:

```sh
git clone https://github.com/Hezkore/appimage-installer.git
cd appimage-installer
./build.sh
```
