# Celular Espejo

[Español](README.es.md)

See and control your Android phone from your Mac, by cable or Wi-Fi. There is nothing to install on the phone.

![The app with a phone connected](docs/screenshot.jpg)

I use an Android phone and a MacBook, and I wanted my phone in a window on the Mac without typing commands in a terminal.

## What you need

- A Mac with macOS 13 or later. It is built for Apple silicon and Intel, but nobody has tested it on an Intel Mac yet. If you do, please open an issue and say how it went.
- A phone with Android 5 or later. I have only tested it on a Pixel 9 Pro with Android 17. Sound needs Android 11, and so does pairing over Wi-Fi.
- A USB cable for the first try.

## Install

1. Download the zip from [Releases](../../releases), open it and move the app to Applications.
2. Open it. macOS will block it the first time because the app is not notarized by Apple. Go to System Settings > Privacy & Security and click "Open Anyway".
3. The app downloads scrcpy from its official GitHub page (13 MB) and checks that the file is the original one. This happens once.
4. Follow the steps on screen to connect the phone.

## In the phone window

| To do this | Use |
|---|---|
| Tap and swipe | Click and drag |
| Back | Right click |
| Home | ⌘H |
| Recent apps | ⌘S |
| Open notifications | ⌘N |
| Copy and paste between both | ⌘C and ⌘V |
| Send a file to Downloads | Drag it to the window |
| Install an app | Drag the APK to the window |

## Get files from the phone

Click "Phone files…" in the app. You will see the latest 300 files in each group: photos and videos, downloads, WhatsApp, and documents and audio. Drag them to the Finder or to another app, or select them and click "Save in Downloads". Hold ⌘ to select several. WhatsApp voice notes and stickers are not listed.

Files you drag to an app such as a video editor stay in Downloads/Celular Espejo, because the editor needs them there. The app also keeps temporary copies of the files it shows and deletes them when you quit.

If two-finger scrolling feels too fast or too slow, change "Trackpad scrolling".

## Known limits

- You cannot drag a file straight out of the phone's picture. Use "Phone files…".

- Some apps, such as banking and video apps, block screen capture and show a black window.
- Closing the app window while the phone files window is closed also closes the phone screen. Minimize it instead.
- While the sound plays on the Mac, it does not play on the phone.
- With "Keep the phone's own screen off", the phone is still unlocked and working. While the window is open, the phone waits 30 minutes before locking by itself. Your own setting comes back when you close it.
- Android turns "Wireless debugging" off by itself from time to time. Turn it on again and the app reconnects.

USB debugging lets a computer control the phone. Only accept the permission on Macs you trust, and turn it off when you no longer need it.

## Build it

You need the Xcode Command Line Tools. Xcode itself is not required.

```sh
./build.sh        # creates dist/Celular Espejo.app
./build.sh test   # runs the tests
```

`Sources/PhoneKit` has the download, the connection and the options. `Sources/CelularEspejo` has the windows. `Helper/ScrollFix.m` is loaded into scrcpy and turns trackpad swipes into a finger on the screen.

Made with Swift, SwiftUI, scrcpy, adb, GitHub Actions and Claude Code.

## Credits and license

The picture, sound and control come from [scrcpy](https://github.com/Genymobile/scrcpy), by Genymobile and Romain Vimont, under the Apache License 2.0. This project is not affiliated with them.

The code in this repository is under the [MIT License](LICENSE).
