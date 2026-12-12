# Installing Muskometer

## Download

1. Go to **[GitHub Releases](https://github.com/jlgolson/muskometer/releases)**.
2. Download the latest **`Muskometer-<version>.dmg`**.
3. Open the DMG and drag **Muskometer** into **Applications**.
4. Eject the disk image.

**Requirements:** macOS 26.0 or later, internet access (Yahoo Finance and GitHub).

## First launch

Open **Muskometer** from Applications (or Spotlight).

If macOS blocks the app, right-click → **Open** once, or download the latest release again.

## Updates

Signed builds include Sparkle (**Settings → General → Check for Updates Now**, or **Check for Updates…** in the app menu). Automatic checks are off until you enable them there.

The update feed is `https://muskometer.org/appcast.xml` (from `docs/appcast.xml` on GitHub Pages). Sparkle downloads release assets from GitHub Releases.

## Find it in the menu bar

Muskometer is a **menu bar app** — there is no Dock icon.

Look for the gain label in the **top-right** of your screen (e.g. `+$46.6B`). Click it to open the popover with per-stock details, refresh, and settings. Elon is the default — click the tagline (“What’s … up to today?”) to follow Zuckerberg, Bezos, Page, Brin, Dell, Ballmer, Ellison, or Huang instead.

If you don't see it, other menu bar items may be hiding it — click the **◀** overflow chevron on the right side of the menu bar.

## Launch at login

1. Click the Muskometer menu bar label.
2. Open **Settings** (or press **⌘,**).
3. Enable **Launch at login**.

## Build from source

1. Clone: `git clone https://github.com/jlgolson/muskometer.git`
2. Open `Muskometer.xcodeproj` in Xcode 26+
3. Scheme **Muskometer**, destination **My Mac**, press **⌘R**

## Uninstall

1. Quit Muskometer (popover → **Quit**, or **⌘Q** if the app is frontmost).
2. Drag **Muskometer** from Applications to the Trash.

Preferences are stored in `~/Library/Preferences/` under the app bundle ID (`org.muskometer.app`).

## Troubleshooting

| Issue | What to try |
|-------|-------------|
| App won't open | Download the latest DMG from Releases; if macOS blocks it, right-click → **Open** once |
| Stale or `—` label | Click **Refresh** or wait for the next auto-refresh |
| Holdings sync message | Check the date and source in Settings → Holdings. Manual edits pause automatic updates for that person. If a check fails, existing counts stay in place. |
| Wrong number overnight | Expected — outside regular hours the label reflects the last regular close |

Questions or bugs? [Open an issue on GitHub](https://github.com/jlgolson/muskometer/issues) or email [info@muskometer.org](mailto:info@muskometer.org).

---

© [Jordan Golson](https://jordangolson.com) · [info@muskometer.org](mailto:info@muskometer.org) · MIT License
