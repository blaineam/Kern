<p align="center">
  <a href="https://wemiller.com/apps/kern/"><img src="docs/readme/icon.png" width="128" height="128" alt="Kern's app icon"></a>
</p>

<h1 align="center">Kern</h1>

<p align="center"><b>Handle letters with care.</b></p>

<p align="center">
  <a href="https://apps.apple.com/app/id6806896106"><img src="docs/readme/app-store.png" height="44" alt="Get Kern on the App Store"></a>&nbsp;
  <a href="https://wemiller.com/apps/kern/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="Four Kern screens on an iPhone: the home screen in the Ocean world, the letter wheel at sunset, a word search in the forest, and a Chain grid in the library">
</p>

Put an r and an n too close together and they turn into an m. That's how "kerning" becomes "keming", and why some people can't look at a restaurant menu in peace. Kerning is the craft of getting that gap exactly right. Kern is a word game that takes the joke completely seriously.

There are three ways to play, one fair score, and a small world around every puzzle that listens to what you spell.

## Read the fine print

- **Three games in one.** Swipe around a letter wheel to fill a tiny crossword, hunt for hidden words, or drag through a grid and build your own.
- **The Daily Kern.** Everyone on Earth gets the same boards each day. Compare notes on Game Center, or keep going with endless free play.
- **A fair fight.** Every puzzle knows what a good score looks like on that exact board, so no game and no setting has an advantage.
- **Worlds that answer back.** Spell CORAL in the Ocean and the sea notices. There are eighteen worlds, and ten of them only turn up in their season.
- **Races by link.** Send a link or a QR code, and friends race you on the same puzzle from an iPhone or a phone's browser.
- **Fine on a plane.** Puzzles, music and even definitions work offline. Only races and Game Center need a connection.

The puzzles are in English. The menus and tutorials speak nine languages.

## Get it

[Kern is on the App Store](https://apps.apple.com/app/id6806896106) for iPhone and iPad, with iOS or iPadOS 26 or later.

You buy it once. Every mode, puzzle and leaderboard is included, along with the Ocean, Sunset and Forest worlds. The other fifteen worlds come in five optional packs, and you get to pick one of those for free. A Player Won subscription, also optional, opens every pack while you're subscribed. If you bought Kern before the packs existed, you keep every world. No ads and no accounts.

## Build it yourself

You need a Mac with a current version of Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to make the project file. Two more open-source projects sit next to Kern, one of them in a folder called `_shared`:

```sh
mkdir typecase && cd typecase
git clone https://github.com/blaineam/Tether.git
git clone https://github.com/blaineam/ark.git _shared
git clone https://github.com/blaineam/Kern.git
cd Kern
brew install xcodegen
xcodegen generate
open Kern.xcodeproj
```

Choose your own team under Signing, then press Run. [How Kern works](docs/HOW-IT-WORKS.md) covers the dictionary, the races and the house rules, and the [design notes](docs/DESIGN.md) explain why everything is the way it is.

## Mind the gap, and lend a hand

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/Kern/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## License

Kern's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with Kern, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Parts made by other people keep [their own licenses](THIRD-PARTY-NOTICES.md).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
