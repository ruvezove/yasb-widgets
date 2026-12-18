# Independent audit and capture plan

Order: independent updater audit; all-widget audit; only then review images,
commit full widget source and README media. No GitHub Release or tag without
separate owner action. Use a clean same-host Windows profile, offline/synthetic
Qt providers and known 1600x1000 AMOLED render. No personal desktop, data or IO.

| Image | Deterministic fixture |
|---|---|
| 01-batteries.png | Fake 74% mouse and 52% headphones |
| 02-clipboard.png | Two synthetic snippets, no real clipboard |
| 03-clock.png | Fixed date and calendar, fictional timezone |
| 04-commandpalette.png | Mock search/launch results, never execute |
| 05-controlcenter.png | Synthetic switches and fake timers |
| 06-displays.png | Fake monitors/resolution options, no real apply |
| 07-drives.png | Mock storage and SMART, no real disks/serials |
| 08-language.png | Synthetic RU/EN layout state |
| 09-msu2.png | Emulated compatible screen and RGB test preview, no USB writes |
| 10-music.png | Dummy track/artist, locally authored cover |
| 11-navigation.png | Right strip/central carousel, solid synthetic backdrop |
| 12-network.png | Fake Wi-Fi and simulated signal, no host SSID |
| 13-notes.png | Locally authored test text |
| 14-notifications.png | Synthetic messages, no Windows notification history |
| 15-powermenu.png | Standard and auxiliary options with inert callbacks |
| 16-shortcuts.png | Fake apps and sorted local/USB shortcut fixture |
| 17-systray.png | Dummy tray icons, no actual taskbar state |
| 18-usb.png | Mock ports/device classes, no hardware IDs/serials |
| 19-volume.png | Fake speakers/streams, no audio configuration changes |
| 20-weather.png | Fictional Testograd, synthetic forecast with no geolocation |
| 21-widgetmenu.png | Mock supported popup routes and disabled Mini screen |

GIF: open the carousel, move focus across items, open/close one synthetic
non-Power popup, and dismiss. Capture fixed-frame offscreen fixture only,
at bounded frame rate, inspect every frame and strip metadata. Put the GIF and
21 screenshots under docs/media, use relative filenames and descriptive alt text
in README. This is a plan, not captured media or publication.
