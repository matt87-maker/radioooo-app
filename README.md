<img src="icon.png" width="128" alt="radioooo app icon">

# radioooo

A small iPhone radio app with four stations, an equalizer and CarPlay support.

**Stations:** Radio Kiss Kiss, RTL 102.5, Radio Deejay and Original 94.4.

## Features

- **CarPlay:** pick a station or a sound preset from the car's screen.
- **10-band equalizer:** drag points on the sound curve, or use a preset.
- **Adaptive sound:** presets that adjust for the car, headphones, Bluetooth or the phone speaker.
- **Reconnects by itself** when the signal drops and comes back.
- **Background and lock screen playback**, with song titles when the station sends them.

## Install

Download `radioooo-1.0-unsigned.ipa` from [Releases](https://github.com/matt87-maker/radioooo-app/releases). It needs iOS 16 or later.

The file is **unsigned**, so an iPhone won't install it directly. You have to sign it with your own Apple ID using a sideloading tool. With a free Apple ID, it has to be signed again every 7 days.

**CarPlay probably won't work in a sideloaded copy**, because it needs a permission that Apple grants to each developer.

## Open and closed parts

The audio engine and the equalizer are closed source, so **the code here doesn't build on its own**.

| Open (in this repository) | Closed |
|---|---|
| iPhone main screen and player | Audio engine: streaming, decoding and output |
| CarPlay screens | Equalizer: presets, tuning and editor |
| Stations and playback control | |
| Artwork, icon and project files | |

No license is granted: you can read the code, but please ask before reusing it.

This is an independent app. It isn't affiliated with the stations, and their names belong to their owners.

© 2026 matt87-maker. All rights reserved.
