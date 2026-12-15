---
name: Encore
description: A native macOS 26 menu bar player for YouTube Music, with a compact Liquid Glass player that grows into a drawer.
colors:
  accent: "#0A84FF"
  warning: "#FF9F0A"
  label: "rgba(255, 255, 255, 0.85)"
  label-secondary: "rgba(255, 255, 255, 0.55)"
  label-tertiary: "rgba(255, 255, 255, 0.25)"
  fill-rest: "rgba(255, 255, 255, 0.06)"
  fill-hover: "rgba(255, 255, 255, 0.07)"
  fill-field: "rgba(255, 255, 255, 0.08)"
  fill-control: "rgba(255, 255, 255, 0.10)"
  fill-selected: "rgba(255, 255, 255, 0.14)"
  fill-on: "rgba(255, 255, 255, 0.20)"
typography:
  title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "15px"
    fontWeight: 600
    lineHeight: "20px"
  headline:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "13px"
    fontWeight: 700
    lineHeight: "16px"
  body:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: "15px"
  body-strong:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: "15px"
  subheadline:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "11px"
    fontWeight: 400
    lineHeight: "14px"
  label:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "10px"
    fontWeight: 500
    lineHeight: "13px"
  caption:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "10px"
    fontWeight: 400
    lineHeight: "13px"
  time:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "10px"
    fontWeight: 400
    lineHeight: "13px"
    fontFeature: "tnum"
rounded:
  panel: "22px"
  icon-well: "22px"
  art-drawer: "18px"
  tile-lg: "12px"
  row: "10px"
  tile: "8px"
  thumb: "6px"
  capsule: "9999px"
spacing:
  hairline: "2px"
  xs: "4px"
  sm: "8px"
  md: "10px"
  panel-margin: "12px"
  stack: "14px"
  list-label: "18px"
  gutter: "24px"
  transport: "26px"
  empty-inset: "32px"
components:
  panel-pill:
    rounded: "{rounded.panel}"
    width: "360px"
    height: "96px"
    padding: "12px"
  panel-drawer:
    rounded: "{rounded.panel}"
    width: "360px"
    height: "620px"
  drawer-header:
    height: "36px"
    padding: "0 14px"
  play-pause-drawer:
    textColor: "{colors.label}"
    size: "52px"
  play-pause-pill:
    textColor: "{colors.label}"
    size: "32px"
  play-collection:
    backgroundColor: "{colors.accent}"
    textColor: "#FFFFFF"
    typography: "{typography.body-strong}"
    rounded: "{rounded.capsule}"
  glyph-button:
    textColor: "{colors.label}"
    rounded: "{rounded.capsule}"
    size: "32px"
  glyph-button-hover:
    backgroundColor: "{colors.fill-control}"
    textColor: "{colors.label}"
    rounded: "{rounded.capsule}"
  tab-item:
    textColor: "{colors.label-secondary}"
    typography: "{typography.body}"
    rounded: "9px"
    height: "30px"
  tab-item-selected:
    backgroundColor: "{colors.fill-selected}"
    textColor: "{colors.label}"
    rounded: "9px"
    height: "30px"
  track-row:
    textColor: "{colors.label}"
    typography: "{typography.body}"
    rounded: "{rounded.row}"
    padding: "5px 8px"
  track-row-hover:
    backgroundColor: "{colors.fill-hover}"
    rounded: "{rounded.row}"
  playlist-row:
    textColor: "{colors.label}"
    rounded: "{rounded.tile-lg}"
    padding: "8px"
  playlist-row-hover:
    backgroundColor: "{colors.fill-hover}"
    rounded: "{rounded.tile-lg}"
  search-field:
    backgroundColor: "{colors.fill-field}"
    textColor: "{colors.label}"
    typography: "{typography.body}"
    rounded: "11px"
    height: "36px"
    padding: "0 12px"
  source-row:
    backgroundColor: "{colors.fill-rest}"
    textColor: "{colors.label}"
    rounded: "{rounded.tile-lg}"
    height: "44px"
    padding: "0 12px"
  source-row-hover:
    backgroundColor: "{colors.fill-control}"
    rounded: "{rounded.tile-lg}"

---

# Design System: Encore

## Overview

Quiet keeps a 72pt square cover beside the track and monochrome controls. The player grows downward into a drawer. Now Playing enlarges the artwork to 266pt. Up Next and Library keep the compact controls above their lists.

Use SF Pro system styles, SF Symbols and one panel of frosted Liquid Glass. Keep YouTube branding out of the chrome.

## Colors

The chrome is colourless: plain frosted glass, one accent, and a set of translucent neutrals that sit on whatever the desktop shows through. Values in the frontmatter are the dark-appearance resolutions of SwiftUI semantic styles; the source refers to the styles, not to the hex values. Check both appearances against a live desktop.

### Primary
Reserve the system accent for starting a playlist. The player transport uses the primary foreground in both sizes.

### Neutral
- **Label** (`.primary`): track titles, the selected tab, active glyphs.
- **Secondary Label** (`.secondary`): artists, subtitles, times, unselected tabs, empty-state copy, the volume speaker icons.
- **Tertiary Label** (`.tertiary`): disclosure chevrons on rows and the placeholder note in an artwork that hasn't loaded.
- **Fills** use primary at 0.07 for row hover, 0.08 for fields, 0.09 behind tabs, 0.10 on glyph hover and 0.14 for selection.

## Typography

**Display Font:** none. Encore has no display tier.
**Body Font:** SF Pro, through SwiftUI system text styles.
**Label/Mono Font:** SF Pro with monospaced digits (`.monospacedDigit()`) for times and percentages.

**Character:** Encore uses the system type styles at their macOS sizes and builds hierarchy from weight and foreground tier. The largest text is the track title in Now Playing.

Use title2 semibold for Now Playing, body semibold for the compact title and callout medium for tab labels. The compact artist and times use caption. The expanded artist and album use body.


**The Numbers Hold Still Rule.** Any number that changes while you watch it (times, percentages) uses monospaced digits.

## Layout

The panel is 360pt wide with 22pt corners and a 12pt outer margin.

- The compact player is 96pt tall with 12pt insets and 12pt between the artwork and controls. The speaker swaps the title for a volume slider. The checkmark restores the title. Like and Save stay beside the transport.
- Click the cover or title for Now Playing. The chevron opens Library. With no track, both paths open Library.
- The 620pt drawer has a top navigation row with the account menu and three tabs. Playlist details and forms replace it with Back. Keep the collapse chevron available during browsing.
- Now Playing centres the cover above the title, rating and save actions, timeline, transport and volume. Up Next shows the queue below the compact player.
- Library starts with search, Liked Songs and the Playlists heading with New Playlist beside it. Search matches playlists and songs. Lists use a 10pt gutter, hidden scroll indicators and fades at the edges.
- **Empty and error states:** centred vertically, with 32pt horizontal insets (28pt in the sign-in prompt), a 12pt or 10pt stack, a headline, secondary callout copy, and standard system buttons.
- **Settings:** a separate window with a standard grouped `Form`, 460pt wide, sized to its content. It uses system controls only.

## Elevation & Depth

Use one regular glass effect on the panel. Use translucent fills for buttons, tabs and fields. Only the large cover casts a shadow (black at 0.3, radius 16, y offset 8). Cover corners measure 13pt in the compact player and 18pt in Now Playing.

## Components

### Playback
Use plain play and pause glyphs with circular hit areas of 32pt in the compact player and 52pt in Now Playing. Disable play without a track. Space toggles playback in Now Playing and Up Next. Keep single-key shortcuts out of text fields.

### Collection Play Button
- **Style:** system `.borderedProminent` with a capsule border shape: the accent fill and a `play.fill` label in callout semibold. Disabled until the playlist's tracks load.
- **Hover play (playlist rows):** a 28pt accent circle with a white `play.fill` replaces the row's chevron on hover, so a playlist starts without opening it.

### Like Glyph
- A Glyph Button with `heart` or, when liked, `heart.fill`, swapped with `.symbolEffect(.replace)`. 28pt in the compact player, 32pt in Now Playing, 26pt on rows. Hidden when signed out or with nothing playing. L toggles it in Now Playing and Up Next; D dislikes, which also skips the song.

### Save Glyph
- A Glyph Button that opens a native menu: the account's playlists as checkable items (checked where the song already is), then New Playlist…, then Like and Dislike. The glyph is `plus.circle` when the song is in no playlist, and the SF Symbol `N.circle.fill` when it is in N playlists (up to 50, then `checkmark.circle.fill`). Its tooltip names the playlists. Encore never draws its own badge: Liquid Glass dims flattened overlays.

### Row Actions and Menus
- Song rows in Library show 26pt glyphs on hover at the trailing edge: like, then save (search results) or remove (`minus.circle`, in playlists you own and Liked Songs), then `ellipsis`. They fade with opacity instead of leaving the view tree, so a menu opened from them stays alive. The row's title gives up room only while hovered.
- The `ellipsis` menu and the right-click menu are the same native menu: Play, Like, Dislike, Save to Playlist ▸, and Remove from This Playlist where it applies.
- Your own playlists get an `ellipsis` menu next to Play with Edit Details… and Delete Playlist…. Deleting asks inline, in place of the Play row, with Cancel and a destructive Delete.

### Toast
- A 28pt capsule at the 0.14 fill with caption-medium text, and a semibold Undo when the action can be taken back. It fades and slides up from the bottom, and clears itself after 4 seconds. Removing a song hides it at once and only sends the change when the toast expires, so Undo needs no second request.

### Playlist Form
- New Playlist and Edit Details share one form: a headline, a 34pt name field at the 0.08 fill with a 10pt radius, a system segmented picker for Private, Unlisted and Public, and, when creating from a song, a switch row ("Start with {song}") at the 0.06 fill with a 12pt radius. Cancel and Create (or Save) are plain capsule buttons, so the accent stays on play controls; Return submits. The segmented picker and switch are system controls and draw their selected state in the accent, the one place it appears off a play control.

### Glyph Button
An icon-only control drawn directly on the glass.
Use circular hit areas, a 0.10 primary fill on hover, a tooltip and an accessibility label.

### Navigation
Place three text tabs inside a 12pt rounded rectangle with 3pt padding. Each tab is 30pt tall. The selection moves between tabs using matched geometry.

### Track Row
- **Layout:** a 40pt thumbnail (6pt radius), title over subtitle (1pt gap), with 10pt spacing and 8pt × 5pt padding.
- **Hover:** a 10pt rounded plate at 0.07, and a secondary `play.fill` at the trailing edge, or the row's actions where it has them (see Row Actions).
- **Current:** a semibold title and a trailing secondary `waveform` animated with `.variableColor.iterative`.

### Playlist Row
- A 48pt tile (8pt radius), a medium callout title over a caption subtitle, and a tertiary trailing `chevron.right`. 8pt padding, with a 12pt hover plate at 0.07. Liked Songs comes first with a heart tile.

### Search Field
- A plain `TextField` inside a 36pt rounded field at 0.08 fill, with a leading secondary magnifying glass and a trailing clear button that appears only when there is text. 12pt inner padding and 16pt outer inset. It sits at the top of Library, reads "Your library and YouTube Music" ("Search YouTube Music" when signed out), and takes focus when the tab appears. Song results dim to 0.6 while a new search runs.

### Scrubbers
Use a 2pt progress line at rest in the compact player. Reveal the slider and times on hover or drag. Now Playing shows elapsed time and duration beside the slider. Seek on release. The volume slider always reflects the listening level.

### Dictation
While ducking, replace the artist with a waveform and the name of the app using the microphone.

### Sign-In Sheet
- **Signed-out Library:** a centred prompt with a 36pt light `person.crop.circle.badge.plus`, a headline, secondary callout copy, and a large prominent capsule button, "Sign In with Google".
- **The sheet:** it replaces the drawer's content and tab bar while signing in. The header row is 52pt, with a 32pt `xmark` glyph button (cancel action), "Sign in with Google" in callout semibold, and a small spinner while a page loads. Google's page sits below in a web view clipped to an 18pt radius with an 8pt inset. While the sheet is up, the panel doesn't hide when it loses focus or on outside clicks.

### Artwork
- `RemoteImage` fills and crops to the frame its caller sets, so wide video thumbnails are cropped rather than letterboxed. Until it loads it shows a quaternary fill with a tertiary `music.note`. It is hidden from accessibility.

### Motion
- **Expand/collapse:** a spring with response 0.42 and damping fraction 0.86, applied to the panel height. Pill and drawer content crossfade (`.opacity`).
- **The art morph:** the artwork shares the matched geometry id "art" between the 72pt cover in the compact player and the 266pt cover in the drawer, so it travels and reshapes along with the panel.
- **Reduce Motion:** the spring is replaced by a 0.2s ease-in-out.
- **Tab and Up Next switches:** a 0.25s ease-in-out. Reduce Motion shortens this to 0.1s. The tab selection plate moves with matched geometry.

## Do's and Don'ts

### Do:
- **Do** keep the panel at 360pt wide, 96pt as a pill and 620pt as a drawer, with a 22pt corner radius, inside a 12pt margin.
- **Do** put new drawer content inside the existing glass, using fills from the ladder (0.06 to 0.20) for plates, fields and selection.
- **Do** use the accent only for controls that start or pause playback, with a white glyph.
- **Do** build icon controls as Glyph Buttons: an SF Symbol, a circular hit area, a 0.10 hover fill, a `.help` tooltip and an accessibility label.
- **Do** fade scrolling lists at their edges and hide their scroll indicators.
- **Do** use SwiftUI system text styles and monospaced digits for changing numbers.
- **Do** keep the expand spring at response 0.42 / damping 0.86 and provide the Reduce Motion ease-in-out.
- **Do** check the light appearance and the ducked state against real captures before relying on them. An offscreen render can verify the layout but cannot reproduce the desktop behind the glass.

### Don't:
- **Don't** use the accent for selection, sliders, links or navigation. Those use `.primary`.
- **Don't** add YouTube or YouTube Music logos or brand colours to the chrome.
- **Don't** add new glass layers for rows, cards or buttons. Keep glass on the panel.
- **Don't** open a separate window or popover for player content. It grows inside the drawer.
- **Don't** introduce fixed brand colours or paint a ground under the glass.
