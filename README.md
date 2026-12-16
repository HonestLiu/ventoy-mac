# ventoy-mac


> The original project: https://github.com/fcjr/ventoy-mac, this project revision for the individual, added a demand function


This is a native macOS port of the official `Ventoy2Disk` ventoy installer cli & gui.

[Ventoy](https://www.ventoy.net) allows you to turn a USB into a multi-iso bootable disk.
This allows you to carry a single usb drive and use it for your files as well as the occasional OS
install.

I daily drive a mac, and occasionally I need to reformat my daily driver usb drive.  It's always frustrating
to have to pull out my linux or windows box to reformat my drive to Ventoy once I'm done.  I hope this is
useful to you too!

Many thanks to [longpanda](https://github.com/ventoy) for their amazing software.

<p align="center">
  <img src="docs/main.png" alt="Ventoy2Disk showing an external drive and its Ventoy partition layout" width="760">
</p>

<p align="center">
  <img src="docs/install.png" alt="Install sheet with partition style, secure boot, and volume label options" width="49%">
  <img src="docs/complete.png" alt="Progress sheet showing the installer log after a successful install" width="49%">
</p>

## Installation

```sh
brew install --cask fcjr/fcjr/ventoy2disk # install the gui app
brew install --cask fcjr/fcjr/ventoy2disk-cli # install the ventoy2disk cli
```

Or grab the [latest release](https://github.com/fcjr/ventoy-mac/releases/latest).

## Usage

Open the app, pick your drive, on the left hand side, click the `+` on the top right, set your desired info,
then hit `Erase and Install`.

Or using the ventoy2disk cli:

```sh
diskutil list external          # find your drive
sudo ventoy2disk -i /dev/disk4  # install
sudo ventoy2disk -u /dev/disk4  # update Ventoy, keeping your files
sudo ventoy2disk -l /dev/disk4  # show what's installed
```

Run `ventoy2disk -h` for the full option list.

## Building from source

Requirements:

- macOS 14 or later
- Xcode or the Xcode Command Line Tools (`cc`, `swift`, `swiftc`, `lipo`, `iconutil`)
- `make`
- Network access on the first `make app` build to download Sparkle 2.9.4

Build the CLI only:

```sh
make                 # produces build/ventoy2disk
```

Build the GUI app bundle (and the CLI helper it embeds):

```sh
make app             # produces build/Ventoy2Disk.app
make dist            # optional: zips the app into build/Ventoy2Disk-<version>.zip
```

The build links against the Sparkle framework, which is downloaded into
`build/Sparkle` on first use. Code signing is optional: if the Developer ID
identity in `Makefile` (`SIGN_IDENTITY`) is not available, the binaries are
left unsigned and you can sign them yourself or run them locally.

If your Command Line Tools SDK declares SwiftUI macros but does not ship the
SwiftUIMacros plugin, point the build at an older SDK:

```sh
make app APP_SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
```

Run the configuration tests and clean build artifacts:

```sh
make test-config     # unit tests for BootMenuConfiguration
make clean           # remove build/
```

## License

GPLv3+, same as Ventoy. Partition layout logic and vendored components are
derived from the Ventoy project, Copyright (c) longpanda <admin@ventoy.net>.
