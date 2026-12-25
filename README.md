# Omarchy Guide

A friendly guide to everything on your [Omarchy](https://omarchy.org/) system, one click away on the bar. It's made for people who are new to Omarchy and want to know what they have, what it does and which keys open it.

![The Omarchy Guide panel](preview.png)

## What it does

- **Shows everything as cards.** Each has a description, features, shortcuts drawn as keys and a button to open it. Prefer something compact? Switch to a list, and the guide remembers.
- **Points out what's new.** Apps and tools that arrived with your Omarchy release come first, with a NEW label.
- **Explains your system.** 93 apps, menus and tools that Omarchy offers, each with a short description and its main features.
- **Adapts to your computer.** It checks what you have installed, and everything else moves to "Not installed". Apps you added yourself appear under "Your other apps".
- **Shows your own shortcuts.** They come from your live key bindings, so they are right even if you've changed them. The most useful window shortcuts are at the end of the cards.
- **Opens things.** Press Enter or click **Open**. Command-line tools open a terminal with a short help page.
- **Keeps your favorites** at the top of the list.
- **Links to the release notes** for the Omarchy version you're running. A dot on the icon tells you when that version has changed.

## Install

```bash
omarchy plugin add https://github.com/mikemoegling/omarchy-guide-plugin.git --enable
```

It needs nothing beyond Omarchy itself.

## Use

Click the compass on the bar, then start typing to search.

| Key | Does |
|---|---|
| ↑ ↓ ← → | Choose a card (in the list, ← → change category) |
| Ctrl + ← → | Change category |
| Enter | Open the entry |
| Ctrl + D | Add to or remove from favorites |
| Ctrl + G | Switch between cards and the list |
| Esc | Clear the search, then close |

To open it from the keyboard, add a line like this to `~/.config/hypr/bindings.lua`, with any keys you have free:

```lua
o.bind("SUPER + ALT + A", "Omarchy Guide", "omarchy-shell mikemoegling.omarchy-guide toggle")
```

## Remove

```bash
omarchy plugin remove mikemoegling.omarchy-guide
rm -r ~/.local/state/omarchy-guide   # your favorites, if you don't want to keep them
```

If you added a key binding, delete that line too.

## Privacy

The guide makes no network requests and sends nothing anywhere. The release notes button opens a GitHub page in your browser. It looks at your installed apps, key bindings and Omarchy version when you open it, and saves only your favorites, your choice of cards or list, and the last Omarchy version you saw, in `~/.local/state/omarchy-guide/state.json`.

## Contributing

The entries are in `data/catalog.json`, where `since` marks the Omarchy release an entry arrived in, and the interface text is in `i18n/en.json`. To add a language, copy `en.json` to that language's code, such as `da.json`. Run the tests with `node --test tests/`.

## License

[MIT](LICENSE). An Occasional Guru project. Not affiliated with Omarchy.
