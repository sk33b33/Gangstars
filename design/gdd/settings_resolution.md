# Window resolution setting

Code: `SettingsStore` (`video/resolution`, `RESOLUTIONS`, `parse_resolution`, `resolutions_for`, `apply_engine`) and the pause menu's Video list.

## Overview
The player picks the window size in Settings > Video. The default stays 1280x720.
## Player Fantasy
A slow PC runs smaller and faster; a strong one runs sharper.
## Detailed Rules
Windowed play only: the window is resized and centred on its screen when the choice changes. Fullscreen uses the screen's own size. The list offers every size from 640x360 to 3840x2160 that fits the screen, plus the current one.
## Formulas
Window position = screen origin + (screen size - window size) / 2.
## Edge Cases
A bad or absurd saved value (not WxH, under 320x180, over 7680x4320) becomes 1280x720. Headless runs never touch the window. A saved size larger than the screen stays in the list.
## Dependencies
`Main.apply_settings` runs `apply_engine` on every change; the canvas stretch (`canvas_items`, `expand`) scales the interface.
## Tuning Knobs
`SettingsStore.RESOLUTIONS`, the default in `DEFAULTS`.
## Acceptance Criteria
Unit checks in `_test_resolution_units`; the menu shows a Window resolution drop-down.
