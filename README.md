<p align="center">
  <img src="docs/assets/sonique.svg" width="92" height="92" alt="Sonique">
</p>

<h1 align="center">Sonique</h1>

<p align="center">Less adjusting. More listening.</p>

<p align="center">
  <img src="docs/assets/mac-menu.gif" width="672" alt="Simulated Mac menu showing a LinkBuds Clip connection, Voice Boost, a switch to WH-1000XM5 and the same menu in dark and light appearances.">
</p>

### On your Mac

1. Pair your LinkBuds Clip or WH-1000XM5 in Bluetooth settings.
2. Open the waveform in the menu bar and choose your headphones.
3. Adjust volume or pick a mode. Drag the Clip coffee cup to change distance.

On iPhone, use the output picker or [Shortcuts](docs/usage.md#use-on-iphone).

<details>
<summary>Build from source</summary>

For macOS 14+ and iOS 17+. Use Xcode, XcodeGen, the iOS Simulator SDK and Python 3.9+ on a Mac. From the project root, run

```sh
./scripts/check
open .build/xcode/Build/Products/Debug/Sonique.app
```

To run on iPhone, open `Sonique.xcodeproj`, select `SoniquePhone` and set your signing team.

[Full guide](docs/usage.md) · [Project documentation](docs/README.md)

</details>

---

<p align="center"><a href="LICENSE">GPL-3.0-only</a> · Independent project, unaffiliated with Sony.</p>
