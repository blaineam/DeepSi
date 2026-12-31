<p align="center">
  <a href="https://wemiller.com/apps/deepsi/"><img src="docs/readme/icon.png" width="128" height="128" alt="DeepSi's app icon"></a>
</p>

<h1 align="center">DeepSi</h1>

<p align="center"><b>See depth, not light.</b></p>

<p align="center">
  <a href="https://apps.apple.com/app/id6449420511"><img src="docs/readme/app-store.png" height="44" alt="Get DeepSi on the App Store"></a>&nbsp;
  <a href="https://wemiller.com/apps/deepsi/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="DeepSi on an iPhone, an iPad and another iPhone: the shape of a person drawn in orange, the same shape in blue, and the gallery of depth photos in five colors">
</p>

Switch off every light in the room. DeepSi doesn't mind. It turns the depth sensors in your iPhone or iPad into a camera that sees shapes instead of light: near things glow, far things fade, and your cat becomes a small glowing hill.

It's fun, a bit eerie, and entirely offline. DeepSi has no account and never goes online. Your captures go to your own Photos library and nowhere else.

## What you can do in the dark

- **Look around.** The live view shows depth as color. It keeps working in a pitch-black room, because the sensors bring their own infrared light.
- **Recolor the world.** Swipe left or right to change the color of everything.
- **Keep what you see.** Tap for a photo. Hold for a video with sound. Both land in a DeepSi album, sorted by day.
- **Try before you buy.** Every locked look can be tried on the live view first.
- **Put it to work.** Shortcuts can fetch your latest captures, and Siri knows how to ask for them.

## Free, and extras

The live view, depth photos, the gallery and the colors Blue, Green and Red are free. The rest is optional, and you buy each part once:

| Extra | What it adds |
|---|---|
| DeepSi Pro | Depth videos with sound, nine more colors, and more for Shortcuts |
| Heat Vision | Eight thermal-style looks. They show distance, not temperature |
| Dual Tone | One color near, another far, with a mixer for your own pairs |
| Custom Tints | Any color there is |

There's no subscription. [Prices are here](https://wemiller.com/apps/deepsi/pricing/). If you had DeepSi before Pro arrived, Pro is already yours.

## Get it

[Download DeepSi from the App Store](https://apps.apple.com/app/id6449420511). You need iOS or iPadOS 26 or later, and a device that can sense depth: a LiDAR scanner (iPhone Pro models since the 12 Pro, iPad Pro since 2020) or a Face ID camera. Two rear cameras work as well, only not as sharply.

## Build it yourself

You need a Mac with a current version of Xcode.

```sh
git clone https://github.com/blaineam/deepsi.git
cd deepsi
open Deepsi.xcodeproj
```

Choose your own team under Signing, then press Run. The Simulator has no depth sensors, so you'll want a real iPhone or iPad.

Curious how a distance becomes a color? [How DeepSi works](docs/HOW-IT-WORKS.md) covers the sensors, the Shortcuts actions and the tests.

## Lend a hand

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/deepsi/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## License

DeepSi's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with DeepSi, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Parts made by other people keep [their own licenses](THIRD-PARTY-NOTICES.md).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
