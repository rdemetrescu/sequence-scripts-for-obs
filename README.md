# Sequence to Scenes / Sources for OBS Studio

Two Lua scripts for **OBS Studio 30+** that build sequences from numbered files
(`Slide1.JPG`, `Slide2.JPG`, …): you point to the first one, click a button, and the
script creates the rest.

**The problem.** You have a PowerPoint talk to show in OBS, exported as images:
`Slide1.JPG`, `Slide2.JPG`, … `Slide40.JPG`. And the slide is rarely alone on the
screen: the same scene has the speaker's camera, the audio from the mixer, a banner, the
event's logo, each in its place and size.

To choose and check each slide before it goes on air, each one needs its own scene or
source. By hand, that means repeating the same steps 40 times: duplicate, pick the
file, type the name, check that nothing moved. Then the speaker sends a new version
with three more slides, or someone asks for a bigger camera, and you go through the
scenes again, often shortly before the event starts.

**The solution.** Set up only the first slide, with everything around it. The script
finds the other files in the folder and creates the remaining scenes or sources, named,
in order and with the slide in the same position and size. The camera, the audio and
the banner are not multiplied: every slide uses the same ones.

Did the slides or the layout change? Update the first one and click the same button:
the sequence is rebuilt. During the event, marks in the names show which item is on air
and which ones were shown last, so you don't lose your place.

It also works with numbered videos (`Clip1.mp4`, `Clip2.mp4`, …), and files that say what
they are (`2 - Interview.mp4`) can give their names to the scenes or sources.

There are two scripts, one for each way of working. They are independent; load only the
one you will use (or both):

| Script | What it does |
|---|---|
| [`sequence-to-scenes.lua`](#one-scene-per-item) | Creates one **scene** per file. |
| [`sequence-to-sources.lua`](#one-source-per-item) | Creates one **source** per file, all in the same scene. |

To put a scene straight into Program with a hotkey, without touching the preview, see
[Direct to Program](https://github.com/rdemetrescu/direct-to-program-for-obs).

This is an independent project, not affiliated with or endorsed by the OBS Project.

## Contents

- [Which style to choose?](#which-style-to-choose)
- [Requirements](#requirements)
- [Installation](#installation)
- [The reference item](#the-reference-item)
- [File names](#file-names)
- [The script's scene list](#the-scripts-scene-list)
- [Videos (Media source)](#videos-media-source)
- [Marks in the name: trail and highlight](#marks-in-the-name-trail-and-highlight)
- [One scene per item](#one-scene-per-item)
- [One source per item](#one-source-per-item)
- [Where to see the log](#where-to-see-the-log)
- [Common messages](#common-messages)
- [Reporting bugs](#reporting-bugs)
- [Credits](#credits)
- [Use of AI](#use-of-ai)
- [Development](#development)

## Which style to choose?

`sequence-to-scenes.lua` and `sequence-to-sources.lua` solve the same problem in
different ways. Load the one that matches the way you operate:

| | One scene per item | One source per item |
|---|---|---|
| Script | `sequence-to-scenes.lua` | `sequence-to-sources.lua` |
| Result | `Talk`, `Talk 02`, `Talk 03`… | `Talk` with `01 - talk (REF)`, `02 - talk`, `03 - talk`… |
| To advance | Select the next scene in the preview | Previous/next hotkeys, or the eye icon |
| Scene list | One row per item | Stays short |

The same source scene works for both: a scene with any name you like (`Talk`)
and, inside it, the reference item. To switch styles, click **❌ Delete…** in the
old script and **✨** in the new one.

## Requirements

- OBS Studio 30 or newer (Windows, Linux or macOS).
- Nothing else: Lua is built into OBS (no Python needed).
- **Studio Mode** on to generate scenes with `sequence-to-scenes.lua`.
  `sequence-to-sources.lua` does not require it.

## Installation

1. Copy the script (e.g. `sequence-to-scenes.lua`) to a fixed folder (e.g.
   `Documents/OBS/scripts`). OBS stores the file's path: if you move or rename the
   file later, you will have to add it again.
2. In OBS: **Tools → Scripts → `+`**, and pick the file.
3. Select the script in the list on the left to see its options on the right.

After updating the `.lua` file, click **↻ (Reload Scripts)**.

The screens, hotkey names and log messages are in English or Portuguese (Brazil).
By default they follow the language of the OBS interface; to fix one, use the
**Language / Idioma** option at the top of each script's screen. Hotkey names
change the next time **Settings** is opened.

**Before the first use**, back up your collection (**Scene Collection →
Duplicate**) and test on the copy.

## The reference item

In both scripts, the first item of the sequence is recognized by the **source
name**, in the pattern:

```
1 - text (REF)        e.g. 1 - news (REF),  01 - talk (REF)
```

- `1` or `01` sets whether the sequence gets leading zeros (`2` or `02`).
- The text is free and identifies the sequence. Use a different one in each scene.
- The text is optional, as in `1 - (REF)`, if the files already say what they are
  (`1 - Opening.mp4`; see [Names from the files](#names-from-the-files)). The scenes script
  never needs it; the sources script does for files like `Slide1.JPG`.
- The source must be an **Image** source or a **Media** source (videos) pointing to
  a file whose name ends or starts with a number (`Slide1.JPG`, `1 - Opening.mp4`); see
  [File names](#file-names). All items of the sequence are of the reference's type; see
  [Videos](#videos-media-source). It may sit loose in the scene or inside an OBS group.
- The names `2 - text`, `3 - text`… are reserved for the other items of the
  sequence.

## File names

The script finds the folder and the pattern from the reference's file. The number may be
at the end or at the start of the name:

| | Number at the end | Number at the start |
|---|---|---|
| Example | `Slide1.JPG`, `Slide2.JPG`… | `1 - Opening.mp4`, `2 - Interview.mov`… |
| Good for | Slides exported all at once | Files named by hand, each one different |
| Rest of the name | Must be the same in all files | Free: it [names the scene or source](#names-from-the-files) |
| Separator (space, `-` or `_`) | Optional, and may vary: `Slide1` = `Slide 1` = `Slide-1` | At least one, or a dot: `3 Final`, `3-Final`, `3_Final`, `3. Final` |
| Extension | The same as the reference's | Any video or audio file or, with an Image reference, any image |

In both:

- Case does not matter (`.JPG` = `.jpg`).
- Leading zeros are optional (`Slide2` and `Slide02` both work; `10` comes after
  `9`).
- Other files in the folder are ignored. With the number at the start, any other file of
  the reference's type that starts with a number and a separator joins the sequence. For a
  Media source that includes audio files: `2 - Song.mp3` next to `2 - Interview.mp4` is a
  [repeated number](#repeated-or-missing-number). Keep the files in a folder of their own.
- The number of the reference's file is the starting point. With the reference on
  `foobar-2.jpg`, item 2 gets `foobar-3.jpg`, item 3 gets `foobar-4.jpg`, and
  `foobar-1.jpg` is ignored.

Tip: exporting from PowerPoint as JPEG already produces `Slide1.JPG`, `Slide2.JPG`…

If the reference's file has both numbers (`1 - Camp 2026.mp4`), the one at the end counts,
unless no other file follows it. If that leaves out files that start with a number, the
log lists them: check whether two files have the same number at the start.

### Repeated or missing number

Instead of guessing, the script creates the item **without a file**, with `🚨🚨🚨`
in its name, and explains why in the log:

- **Repeated number**: both `Slide8.JPG` and `Slide08.JPG` exist.
- **Missing number** in the middle: `Slide14.JPG` exists, but `Slide13.JPG` does not.

The scene becomes `Slide 08 🚨🚨🚨`; the source, `08 🚨🚨🚨 - talk`. Fix the folder
and generate again: the item comes back without the mark.

If **more than 50 numbers** are missing, the script assumes there is a stray file in
the folder (e.g. `20251221.jpg` among `1.jpg` and `2.jpg`) and changes nothing.

### Names from the files

With the number at the start, the rest of the file name goes into the name of the scene or
source, exactly as it is in the file. **Names when the files start with a number**, on each
script's screen, sets the format for all sequences. For the file `2 - Interview.mp4`, with
the base scene `Event` and the reference `01 - videos (REF)`:

| Scenes script | | Sources script | |
|---|---|---|---|
| **Scene 02 - file name** (default) | `Event 02 - Interview` | **02 - file name - text** (default) | `02 - Interview - videos` |
| **Scene - file name** | `Event - Interview` | | |
| **02 - file name** | `02 - Interview` | **02 - file name** | `02 - Interview` |
| **file name** | `Interview` | **file name** | `Interview` |

- The first file belongs to the base scene and to the reference, so its description is
  added to **their** names: `Event` becomes `Event - Opening`, and `01 - videos (REF)`
  becomes `01 - Opening - videos (REF)`. **❌ Delete** gives them back the names you chose.
  You can rename them meanwhile: `Event - Opening` → `Party - Opening` makes `Party` the
  name you chose, and the created scenes follow it. The same goes for the reference and
  the created sources.
- An item without a description (`3.mp4`) or [without a file](#repeated-or-missing-number)
  keeps the usual name (`Event 03`), whatever the format.
- Without a text in the reference, the default format of the sources script gives
  `02 - Interview`, and `01 - (REF)` becomes `01 - Opening (REF)`.
- With **Scene - file name**, a number 1 at the end of the base scene's name is left out of
  the others: `Event 01` gives `Event - Interview`, but `Event 2` gives `Event 2 - Interview`.
- A new format applies the next time you generate.
- Names are unique in the whole of OBS. If two files have the same description, or another
  scene or source already has the name, the sequence is not changed and the log says which.
- Both scripts can use the same scene with the same short format, as long as the
  [dot](#a-dot-before-the-created-scenes) is on: without it, their names would be equal.

## The script's scene list

Each script has its own list, on its screen, and only acts on the scenes in it, one
per row. Use the list's own buttons to add (**+**), remove, edit and reorder, and
type the name exactly as in the OBS scene list, with accents and upper/lower case.

If a name matches no scene, a ⚠️ warning shows right below the list. The row stays
there, so you can fix it or create the scene later. The warning is checked when the
list is edited and when the script is selected. A repeated scene leaves the list by
itself, also with a warning.

If you rename the scene in OBS, the list follows by itself. The Scripts window may
keep showing the old name until you edit the list, select another script and come
back, or reload the scripts; this does not affect how it works.

## Videos (Media source)

The reference may be a **Media** source instead of an Image source. The script then
creates Media sources, one per video (`Clip1.mp4`, `Clip2.mp4`…), and copies to each
one the reference's settings, filters and audio settings (volume, mute, balance, sync
offset, monitoring, tracks and *Hide* in the audio mixer).

- **Local File** must be checked in the reference: a network source (URL) cannot
  be a sequence.
- Set up the reference before generating, the way the videos should play. In
  particular:
  - **Restart playback when source becomes active** (on by default): each video
    starts from the beginning when it shows.
  - **Close file when inactive**: hidden videos do not keep their files open. With
    many videos, check it; the log gives a tip when it is off.
- Every Media source shows up in the **audio mixer**. With many videos, hide the
  reference in the mixer (⋮ → *Hide*) before generating: the copies come hidden too.
- Only the visible item plays its audio: hidden items are silent.
- With the number at the end, a sequence has a single extension: `Clip1.mp4` does not pick
  up `Clip2.mov`. With the number at the start, `1 - Opening.mp4` and `2 - Interview.mov`
  go together.

To change something for all videos, change the reference and generate again.

After generating, each video is an independent source: you can adjust the volume of
one of them in the mixer, for example. But every Generate deletes the copies and
recreates them from the reference, so adjustments made directly on a copy (volume,
mute, monitoring, filters…) are lost. Make them after the last Generate.

## Marks in the name: trail and highlight

Two options on the scripts' screens, independent and on by default:

| Option | Scenes | Sources |
|---|---|---|
| **Mark the last … shown in their names** (trail) | yes | yes |
| **Highlight the visible item in its name** (👈) | — | yes |

### Trail

The last three items shown get a mark at the end of their names:

| Mark | Meaning |
|---|---|
| 🔴 | In Program now. |
| ⭕ | Was the last one, but is not on air (something outside the sequence went on air). |
| ● | Second to last. |
| • | Third to last. |

Only one sequence at a time has a trail: showing an item of another one removes the
marks of the previous one.

To clear the trail:

- Use the **🧹 Clear trail** button or a hotkey (type `Sequence to Scenes` or
  `Sequence to Sources` in the filter of **Settings → Hotkeys**).
- **With sources**, you can also turn off the eye of the only visible item of the
  sequence.

Whatever is on air keeps its 🔴 after clearing. The trail also restarts when you
generate again, when you turn the option off and when you reopen OBS.

In the scenes script, a base scene without generated scenes is not marked. So, if you
use the same scene only with the sources script, its name stays clean.

### Highlight of the visible item

In the sources script, the item with its eye on gets a 👈, after the trail mark. In
Studio Mode, it is the preview's item:

```
15 - talk  •
16 - talk  ●
17 - talk  🔴        on air
18 - talk  ⚫   👈   visible in the preview
```

The ⚫ is not a trail mark: it only holds its place, so that the 👈 line up. It is
barely visible with the dark theme. With the trail off, it is not used.

### Caveats

- The mark is part of the name in OBS. The scripts ignore it, but outside
  programs that switch scenes by name (Stream Deck, for example) may not find a
  marked scene. In that case, turn the trail off in the scenes script. The scenes
  script's screen reminds you of this with a yellow warning; check **Got it** to make
  it discreet.
- The OBS panel cuts off long names, and the mark is at the end. If it does not show,
  widen the panel or use a shorter text.

## One scene per item

Script: `sequence-to-scenes.lua`. From a base scene, it creates the scenes
`Slide 02`, `Slide 03`… one per file.

> ⚠️ **Do you use Stream Deck or another program that switches scenes by name?** The
> trail changes the scene names (`Talk 13` becomes `Talk 13  🔴`), and the program may
> not find them. In that case, uncheck **Mark the last scenes shown in their names** on
> the script's screen. [Learn more](#marks-in-the-name-trail-and-highlight).

### Options and buttons

| Element | What it is for |
|---|---|
| **Base scenes** | The [scene list](#the-scripts-scene-list). Each row is a sequence. |
| **Names when the files start with a number** | The [format](#names-from-the-files) of the names of the created items. |
| **Mark the last scenes shown in their names** | Turns the [trail](#trail) on or off. On by default. |
| **Start the names of the created scenes with a dot** | Sets them [apart from the base scene](#a-dot-before-the-created-scenes). On by default. |
| **✨ Generate all scenes of the sequences** | Creates (or recreates) the scenes of all sequences in the list. |
| **🧹 Clear trail** | Removes the trail marks, except the one of the scene on air. |
| **❌ Delete created scenes (from 2 on)** | Removes the scenes created by the script in the listed sequences, without recreating them. The base scene stays. |

### Base scenes and names

Each sequence is defined by a **base scene**: a scene with a
[reference item](#the-reference-item). The scene's name is free. The base scene is
item 1 of the sequence: it shows the first file, and the other scenes are copies of
it.

The generated scenes get the base scene's name plus the number, with the reference's
leading zeros (and the description, for [files that have one](#names-from-the-files)):

| Base scene | Reference | Generated scenes |
|---|---|---|
| `Talk` | `1 - talk (REF)` | `Talk 2`, `Talk 3`… |
| `Talk` | `01 - talk (REF)` | `Talk 02`, `Talk 03`… |
| `Talk 1` | `1 - talk (REF)` | `Talk 2`, `Talk 3`… |

- If the base scene's name already ends in the number 1, numbering continues from
  there.
- Two sequences cannot generate the same names (e.g. `Slide` and `Slide 1`).

#### A dot before the created scenes

The names of the created scenes start with a dot, so that the scene list shows where each
sequence starts. It helps most with the [name formats](#names-from-the-files) that have no
number:

```
Event - Opening      base scene
· Interview
· Awards
Worship              another scene
```

The base scene has no dot. To do without it, uncheck **Start the names of the created scenes
with a dot** and generate again. The other examples on this page leave the dot out.

#### Setting up the base scene (once)

The base scene is a normal scene, built any way you like (camera, logo etc.), with
**one Image or Media source** pointing to the first file.

- Give that source a name in the [reference item](#the-reference-item) pattern, for
  example `01 - talk (REF)`. The other sources in the scene (logo, background…)
  are part of the layout and may have any other name.
- The base scene may have only one reference.
- The item's position, size, crop, filters, visibility, layer and lock are copied to
  all generated scenes.
- The other elements (camera, logo…) are **shared**: they are the same sources in
  every scene, not copies.
- The reference may be inside an OBS **group**. Each generated scene gets its own
  copy of the group, which OBS names with a number (`Slides 2`, `Slides 3`…); the
  group's other items stay shared.

#### What Generate does

On every run, the script **deletes the scenes 02…N of the sequence and recreates
them all** from the base scene. So layout changes in the base scene always apply, and
scenes dragged out of order go back in place. At the end, the preview goes back to
the scene that was selected.

> Hotkeys or transitions set directly on a scene 02+ are lost on every run. Set them
> on the base scene.

### Usage

1. Point the base scene's reference item to the first file of the sequence.
2. Turn on Studio Mode and do not leave a scene created by the script on air.
3. Click **✨ Generate all scenes of the sequences**.
4. Check the [log](#where-to-see-the-log).

When the files change, repeat these steps.

If there already are scenes `Slide 02`, `Slide 03`… made by hand, delete them first:
the script does not touch scenes it did not create.

### Hotkeys for Generate and Delete

In **Settings → Hotkeys**, type `Sequence to Scenes` in the filter. Besides
`clear trail`, there are two hotkeys for `generate scenes` and two for
`delete created scenes`. No key comes set: choose combinations that are hard to press by
accident.

- **(preview scene's sequence)** acts only on the sequence of the preview scene: its base
  scene or any scene generated from it (`Talk 05` acts on `Talk`). Outside Studio Mode,
  Delete uses the selected scene.
- **(all listed sequences)** acts on the whole list, like the buttons, whatever is in the
  preview.
- With the first one, if the preview scene is not part of any listed sequence, nothing
  happens; when generating, the log says so.
- The same safeguards as the buttons apply (nothing on air is changed, Studio Mode is
  needed to generate).
- Some combinations already belong to OBS, such as Ctrl + Shift + C (copy filters). On
  Linux with Wayland, the script's hotkey does not respond while the OBS one is active
  (here, with a source that has a filter selected); on Windows and on Linux with X11,
  both act.
- On **Linux with Wayland**, hotkeys (of any script) only work with the OBS window
  focused.

#### Same keys in both scripts

With both scripts loaded, you can give the same key to their **delete** hotkeys, and to
their **clear trail** ones. OBS shows a duplicate-hotkey warning, but runs both. With the
delete hotkey, only the script that has something to delete writes to the log. Use
different keys to **generate**, or both will create their items.

### Renaming the base scene

The created scenes are renamed along: `Slide 01` → `Talk 01` takes `Slide 02` to
`Talk 02` etc. The ones you renamed yourself keep their names.

### Renaming or duplicating a created scene

- A created scene that you **rename** still belongs to the sequence: **❌ Delete** removes
  it, and **✨ Generate** recreates it with the usual name. For a name to last, change the
  file's name.
- A created scene that you **duplicate** in OBS is yours: the script does not touch the
  copy. Use this to keep one.

### Safeguards

- Only touches scenes created by the script. The item of each one carries an invisible
  mark that tells its sequence, whatever the scene's name is. `Opening`, `Closing` etc. are
  never touched.
- Never deletes or changes the base scene, except for the
  [description](#names-from-the-files) in its name.
- If an item 02+ of the sequence is **on air**, the sequence is not changed.
- If the base scene's own file is not in the folder (empty folder, files not copied
  yet, wrong path), or if the numbering jumps too far, the sequence is not changed.
- If there is a scene with the sequence's name that was not created by the script, or
  if a name to create is taken, the sequence is not changed.
- If a created scene is inside another scene of yours, the sequence is not changed: it
  would vanish from there.
- Item sources created by the script that were left without a scene are deleted when
  generating and when deleting.
- If you used a created slide's item in another scene of yours, it is not deleted from
  there.
- An error in one sequence does not stop the others.

In the OBS panels you will see:

```
Scenes:   Slide 01, · Slide 02, · Slide 03 …
Sources:  inside "· Slide 03" there is "· Slide 03 · item 3"
          (the number at the end is the number of the FILE it shows)
```

## One source per item

Script: `sequence-to-sources.lua`. All items stay inside a single scene, and one shows
at a time.

### Reference and names

It is the same [reference item](#the-reference-item) as in the other script. Example,
with the reference on `5.jpg`:

```
01 - talk (REF)   ← 5.jpg, visible (you create it)
02 - talk         ← 6.jpg, hidden  (the script creates it)
03 - talk         ← 7.jpg, hidden
```

- **One reference per scene.** For another sequence (announcements and sermon, for
  example), use another scene. With two references in the same scene, the hotkeys,
  the trail and the item shown would be ambiguous: the script warns and does not
  generate, navigate or mark anything in it. **❌ Delete** still works, to clean the
  scene.
- The text is free, but must be different in each sequence: source names are unique
  in the whole of OBS.
- `1` generates `2`, `3`…; `01` generates `02`, `03`…
- The number in the name is the position in the sequence, not the file's number.
- Files that start with a number can [name the sources](#names-from-the-files).
- The new sources copy position, size, crop, filters and lock from the reference.

#### Renaming the reference

The created sources are renamed along: `01 - talk (REF)` → `01 - event (REF)` takes
`02 - talk` to `02 - event` etc. This also works with an item on air. Some keep their names:

- the ones you renamed yourself;
- the ones without the text in their names, in the shorter [formats](#names-from-the-files);
- the ones whose new name is already taken in OBS; the log says which.

If the new name is outside the pattern (e.g. without `(REF)`), no source is renamed.

#### Items inside a group

The reference may sit loose in the scene or inside an OBS **group**. The created
sources go to the same place:

```
Camera
▾ Slides                ← group
    01 - talk (REF)
    02 - talk
    …
    30 - talk
Logo
```

- The source list is tidier: the collapsed group shows a single row.
- You can move, resize or hide all items at once, through the group.
- The reference decides the place. **✨ Generate** deletes the sources created before,
  wherever they are, and recreates them next to it. If you group the items and leave
  the reference out, they go back out of the group, which is left empty; the log
  warns.
- If the group is hidden, no item shows, even with its eye on.

### Usage

1. Add the scene name to the [script's list](#the-scripts-scene-list) (once).
2. Point the reference to the first file of the sequence and click
   **✨ Generate all sources of the sequences**. When the files change, repeat: the sources
   created before are deleted and recreated. No item from 2 on can be on air; item 1
   can.
3. To clean everything, use **❌ Delete created sources (from 2 on)**: it removes the
   sources created by the script in the listed scenes. The reference stays.
4. **🧹 Clear trail** removes the [trail](#trail) marks, except the one of the item
   on air.

> ⚠️ **Outside Studio Mode**, the item on air is only protected while streaming,
> recording or using the virtual camera. If you only show the scene on a projector,
> Generate and Delete go back to item 1. Turn on Studio Mode to have the protection.

Generate and Delete also have hotkeys, two of each, with no key set by default:

- **(preview scene)** acts only on the preview scene (outside Studio Mode, the selected
  one). If it is not in the list, nothing happens; when generating, the log says so.
- **(all listed scenes)** acts on the whole list, like the buttons.

### Previous / next item

The **◀ Previous item** and **Next item ▶** buttons show one item at a time. To use
hotkeys, type `Sequence to Sources` in the filter of **Settings → Hotkeys**.

- The same keys work for all scenes: they act on the scene in the **preview** (or on
  the selected scene, outside Studio Mode).
- They only touch the reference and the items created from it. Camera, logo etc.
  stay as they are.
- Navigation stops at the last item and at the first: it does not wrap around. To
  start over, turn on the eye of item 1 or use **◀ Previous item** until you get
  there.
- They only work for the scenes in the script's list. Once a scene leaves the list,
  the script no longer touches it; the sources already created stay there.
- Turning on an item's eye by hand also hides the others of the same sequence.
- The [marks in the name](#marks-in-the-name-trail-and-highlight) show, in the source
  list, which item is visible and which were the last ones shown.
- The order is that of the files, whatever the [name format](#names-from-the-files), not
  the position in the source list. If an item moves out of place in the list, it is still
  shown in its turn; **✨ Generate** puts the list back in order.

#### About the keys

Choose the keys you prefer and test them on your system before the event. Some already
do something in OBS:

- **Arrows, Page Up and Page Down** move the selection in the focused list; in the scene
  list, they change the preview scene. Ctrl + ↑ / ↓ changes the order of the selected
  source.
- After you click an item's **eye or padlock**, that button keeps the focus: the arrows,
  even with Ctrl, jump between the buttons, and the space bar turns the item on or off.
  Click the name of a source or scene to get out of there.

See also the notes on OBS's own combinations, Wayland and using the same key in both
scripts, in [Hotkeys for Generate and Delete](#hotkeys-for-generate-and-delete).

Holding a key down advances only one item: OBS does not repeat hotkeys.

## Where to see the log

- **Tools → Scripts → Script Log**: a window that can stay open on the side and shows
  at once what the script writes.
- The same messages go to the general log: **Help → Log Files → View Current Log**.

Messages about a scene start with its name, for example:

```
[Slide 01] 19 items: 14 scenes removed, 18 created (1 without a file).
```

## Common messages

"Sequence" is each base scene of the scenes script and each reference of the
sources script.

| Message | What to do |
|---|---|
| Turn on Studio Mode before generating. | Turn on **Studio Mode** in the controls. |
| No sequence configured. / No scene in the list. | Add a scene to the script's list. |
| Sequences with the same prefix | Two base scenes generate the same names (e.g. `Slide` and `Slide 1`). Keep only one. The other sequences are generated normally. |
| Base scene not found. / Scene not found. | The name in the list matches no scene. Check accents, case and spaces, or remove the row. |
| No reference in the scene / No reference in the base scene | Give the source of the first item a name in the pattern `1 - text (REF)`. |
| There is more than one reference in the base scene / More than one reference in the scene | Leave only one source with `(REF)` in its name. For another sequence, use another scene. |
| The reference is a Media source without a local file | Check **Local File** in the reference's properties. |
| Invalid reference file | The reference must point to a file whose name ends in a number (`…1.JPG`) or starts with one (`1 - ….mp4`). |
| … the reference needs a text | In the sources script, `1 - (REF)` only works with files that start with a number. Use `1 - text (REF)`. |
| … with the number at the start, were left out | The files were read by the number at the end. Fix the names if that is not what you want; see [File names](#file-names). |
| The reference file is not in the folder | Copy the files before generating, or fix the item's path. |
| Folder does not exist | Check the path of the reference item. |
| The numbering jumps too far up to '…' | Remove from the folder the file that is not part of the sequence. |
| 'Slide 05' is on air / '05 - slides' is on air | Put scene 1 (the base scene) or item 1, or another scene, in Program and try again. |
| These scenes have the sequence's name but were not created by this script | Scenes made by hand. Rename or delete them. |
| Did not rename '…': '…' already exists. | You renamed the base scene or the reference, and this created item could not follow it. Free the name and generate again. |
| A scene or source already exists with the name of … | Rename or delete whatever is taking the name. In the sources script, it may be the same text used in two references. |
| More than one item would be called … | Two files have the same description. Rename one of them or choose a [name format](#names-from-the-files) with the number. |
| The source '…', created by this script, is also in the scene '…' | Remove the source from that other scene. |
| The scene '…', created by this script, is inside the scene '…' | Remove the created scene from that other scene. |
| 'Slide 08 🚨🚨🚨' was created without a file | Repeated or missing number in the folder. Fix it and generate again. |
| The preview scene is not part of any listed sequence / The preview scene is not in the list | This Generate hotkey acts only on the preview scene. Select a scene of the list in the preview, or use the hotkey for all. The Delete hotkey says nothing in this case. |

## Reporting bugs

Open an [issue](https://github.com/rdemetrescu/sequence-scripts-for-obs/issues) with what you did, what
you expected and what happened. Include the OBS version, the operating system and the
messages from the [log](#where-to-see-the-log).

## Credits

The previous/next navigation of `sequence-to-sources.lua` was inspired by
`source-toggler-and-chooser.lua`, published on the OBS website, which in turn is based
on Exeldro's *source toggler*. That script shows one source at a time among all of a
scene's or of an OBS group's; the idea of using groups also came from it. This one
goes only through the reference item and the sources created from it, loose in the
scene or in a group.

## Use of AI

These scripts were developed with the help of Claude (Anthropic), which wrote much of the
code, tests and documentation. The author defined the features and behavior and
tested the scripts in OBS Studio.

## Development

The two scripts are single files, ready to load in OBS, but part of them is built:

```
common/shared.lua       code shared by both scripts
locale/en-US.ini        texts, one file per language: [shared] goes into both
locale/pt-BR.ini        scripts, and each script has its own section
tools/sync.py           copies common/ and locale/ into the scripts
tools/release_notes.py  notes of a version, from CHANGELOG.md (used by the release)
```

Code that is the same in both scripts goes in `common/shared.lua`, never repeated in
each one. Functions that are only similar, with logic of their own, may stay separate.

The copied parts sit between `-- >>> BEGIN` and `-- <<< END` marks: do not edit them
in the scripts. After changing `common/` or `locale/`, run:

```
python3 tools/sync.py           # updates the scripts
python3 tools/sync.py --check   # only checks (also run on every push)
```

and click **↻ (Reload Scripts)** in OBS. The check also reports texts missing in a
language and `%s` that differ between languages.

To release a version, add its section to `CHANGELOG.md` (`## [1.2.0] - date`), then
tag it (`git tag v1.2.0`) and push the tag. The Release workflow writes the version
into the scripts and publishes them with the changelog notes.
