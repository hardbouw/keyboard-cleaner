# Keyboard Cleaner

Lock your Mac's keyboard behind a black screen while you clean it.

## Description
Keyboard Cleaner blocks the keyboard, and the trackpad and mouse if you want, so wiping the keys doesn't type, click or open anything. Nothing you type is stored and there is no network code.

## Download
[KeyboardCleaner-1.0-mac-arm64.zip](https://github.com/hardbouw/keyboard-cleaner/releases/download/v1.0/KeyboardCleaner-1.0-mac-arm64.zip) for macOS 14 or newer on Apple silicon, from the [latest release](https://github.com/hardbouw/keyboard-cleaner/releases/latest).

Unzip it and move the app to Applications. It is not notarised, so macOS blocks it the first time: open it once, then choose **Open Anyway** under **System Settings → Privacy & Security**. Then allow it under **Accessibility**, which macOS requires for blocking keys.

## Features
- **Lock:** the whole keyboard, including shortcuts like ⌘Tab, behind a black screen. Trackpad and mouse too, if you turn that on.
- **Unlock:** hold ⌘Q for 2 seconds, hold both ⌘ keys for 2 seconds, or wait for the timer (1 to 15 minutes). If the trackpad isn't locked, move the pointer and hold the on-screen button.

macOS does not let apps block the power / Touch ID button, the lock screen, or some security prompts.

## Screenshots
<img src="docs/screenshots/start.png" alt="The start window" width="380">

## Project structure
```
keyboard-cleaner/
├── Sources/KeyboardCleaner/       # the app; InputBlocker.swift is the only code that sees input
│   └── About/                     # the About page shared with my other apps (copied in)
├── Sources/UnlockCore/            # the unlock logic
├── Tests/                         # its tests
├── AboutBundle/, about-page.json  # the About page's data, changelog and licences
├── build.sh, release.sh           # build the app; test, build and zip it
└── releases/mac/                  # the newest build
```

## Build & run locally
Needs Xcode or its command line tools.

```bash
./build.sh      # builds build/release/Keyboard Cleaner.app
swift test      # tests the unlock logic
./release.sh    # tests, builds and zips the app into releases/mac/
```

Debug builds accept `--self-test <result file>`: it locks for up to 20 seconds and checks that nothing gets through.

## About
Keyboard Cleaner is a free app by Hardus Bouwer. If it saved you from typing gibberish, a small gift keeps these apps free.

- **Support my work:** a small gift keeps these apps free. Pay any amount with PayShap (ShapID `0723755590@fnb`), or e-mail for bank details.
- **Get in touch:** [apps@hbit.co.za](mailto:apps@hbit.co.za) · [hbit.co.za](https://hbit.co.za). Questions, ideas or a bug? No sign-up, it goes straight to me.
- **Built with Claude:** designed and directed by Hardus Bouwer; the code was written with Claude Code by Anthropic.
- **More apps:** Free: [Disk Scout](https://github.com/hardbouw/diskscout), [DroidDeck](https://github.com/hardbouw/droiddeck), [Photo Measure](https://github.com/hardbouw/photo-measure), [ImagePrinter](https://github.com/hardbouw/ImagePrinter), [PhotoMark](https://github.com/hardbouw/photomark), [ReaderDeck](https://github.com/hardbouw/readerdeck), [Sonoff Dashboard](https://github.com/hardbouw/sonoff-dashboard), [ScanDeck](https://github.com/hardbouw/scandeck), [CodeDeck](https://github.com/hardbouw/codedeck), [SpeedDeck](https://github.com/hardbouw/speeddeck), [Keyboard Cleaner](https://github.com/hardbouw/keyboard-cleaner), WatchDesk, YoutubeDeck. For businesses: ServiceDeck, Toolify, MailDeck.
- **Need a custom app?** [E-mail me](mailto:apps@hbit.co.za?subject=I%20need%20a%20custom%20app).
- **Changelog:** in the app’s About page (`about-page.json`).

## Author
Hardus Bouwer ([hardbouw](https://github.com/hardbouw)).
