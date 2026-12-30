# Changelog

Changes to `sequence-to-scenes.lua` and `sequence-to-sources.lua`. The two scripts
share one version number. The format follows [Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

First public version.

### Added

- `sequence-to-scenes.lua`: one scene per numbered file, from a base scene.
- `sequence-to-sources.lua`: one source per numbered file, all in the same scene,
  with previous/next item buttons and hotkeys.
- Image and Media (video) sources.
- Files numbered at the end (`Slide1.JPG`) or at the start (`1 - Opening.mp4`). In the
  latter, the rest of the file name goes into the name of the scene or source, in the
  format you choose.
- A dot before the names of the created scenes (`· Talk 02`), which can be turned off.
- Renaming the base scene or the reference renames the created scenes or sources along.
- Trail marks on the last items shown, and a highlight on the visible item.
- Hotkeys to generate and delete, either for the preview scene or for the whole list, and
  to clear the trail.
- English and Portuguese (Brazil).
