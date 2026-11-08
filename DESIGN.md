---
name: DLChat
description: A glove-friendly radio console for sending and reading private messages as spoken words.
colors:
  obsidian: "#0B0D0C"
  panel: "#161917"
  hairline: "#2A2E2B"
  edge: "#3A3F3B"
  bone: "#E8E6DF"
  ash: "#9C9A93"
  neon-green: "#39FF14"
  danger-coral: "#FF7366"
  danger-on-bone: "#B3261E"
  ink-soft: "#4A4943"
typography:
  display:
    fontFamily: "SF Pro Rounded"
    fontSize: "54pt"
    fontWeight: 700
    lineHeight: 1.1
  count:
    fontFamily: "SF Pro Rounded"
    fontSize: "56pt"
    fontWeight: 700
  title:
    fontFamily: "Manrope"
    fontSize: "Title 2 (22pt, scales)"
    fontWeight: 600
  body:
    fontFamily: "Manrope"
    fontSize: "Body (17pt, scales)"
    fontWeight: 400
  label:
    fontFamily: "Manrope"
    fontSize: "Headline (17pt, scales)"
    fontWeight: 600
  caps:
    fontFamily: "Manrope"
    fontSize: "Footnote or Caption (scales), uppercase, tracking 1.2"
    fontWeight: 600
rounded:
  chip: "9999pt"
  panel: "28pt"
  bubble: "22pt (6pt on the speaker's corner)"
  pill: "9999pt"
spacing:
  xs: "8pt"
  sm: "12pt"
  md: "16pt"
  lg: "20pt"
components:
  button-primary:
    backgroundColor: "{colors.neon-green}"
    textColor: "{colors.obsidian}"
    rounded: "{rounded.pill}"
    height: "64pt"
    glow: "neon-green at 35%, 14pt"
  button-secondary:
    backgroundColor: "transparent"
    textColor: "{colors.bone}"
    border: "1pt {colors.edge}"
    rounded: "{rounded.pill}"
    height: "64pt"
  button-danger:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.danger-coral}"
    border: "1pt {colors.edge}"
    rounded: "{rounded.pill}"
    height: "64pt"
  word-chip:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.bone}"
    border: "1pt {colors.hairline}"
    rounded: "{rounded.chip}"
    height: "48pt"
  word-chip-missing:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.danger-coral}"
    border: "2pt {colors.danger-coral}"
    rounded: "{rounded.chip}"
    height: "48pt"
  field:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.bone}"
    border: "1.5pt {colors.ash}; 2pt neon-green with glow when focused"
    rounded: "{rounded.panel}"
    padding: "18pt"
  group-pill:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.bone}"
    border: "1pt {colors.hairline}"
    rounded: "{rounded.pill}"
    height: "48pt"
  chat-bubble-sent:
    backgroundColor: "{colors.bone}"
    textColor: "{colors.obsidian}"
    rounded: "{rounded.bubble}"
  chat-bubble-received:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.bone}"
    border: "1pt {colors.hairline}"
    rounded: "{rounded.bubble}"
---

# Design System: DLChat

## Overview

**Creative North Star: "Blackout Signal"** (owner pick, 2026-11-07, from four directions on the design canvas)

DLChat looks and behaves like well-made field gear: one unmistakable action per screen, large soft-edged controls, and nothing that needs a second look. It is used in the dark, outdoors, with one hand busy holding a radio, often by someone stressed. The system removes decisions rather than adding polish.

Everything sits on near-black obsidian. Content lives on slightly lighter panels with hairline edges. Two soft colours (obsidian and bone) carry the screen; one loud neon green says "do this" or "this is live", and a single coral says "something is wrong or destructive". Shapes are pills and generous rounded panels; chat bubbles have one tight corner pointing at the speaker. Small labels (tabs, status) are uppercase and tracked out. Motion is short and physical and never decorates.

**Key Characteristics:**
- One primary action per screen, at the bottom, in reach of a thumb.
- Controls are at least 48pt, primary actions 64pt pills, so gloves work.
- Dark only in v1 (a deliberate choice for night use). The app forces the dark appearance; a light theme is a later decision.
- Words are the content: when a word is being read aloud it is shown at display size.
- No gradients and no glass. The only shadow is the neon glow, and it appears only on the primary action, a focused field, a live status dot and Chat's Send button.

## Colors

Obsidian and bone, one neon green and one coral, each with exactly one meaning.

### Primary
- **Neon Green** (#39FF14): the single primary action on a screen, live connection, progress and "verified" states. Obsidian text on it is far above 7:1.

### Secondary
- **Danger Coral** (#FF7366): a missing word and anything destructive (wipe), on dark surfaces.
- **Danger on Bone** (#B3261E): the same meaning inside a bone (sent) chat bubble, 5.6:1.

### Neutral
- **Obsidian** (#0B0D0C): the screen background.
- **Panel** (#161917): panels, fields, chips, received bubbles.
- **Bone** (#E8E6DF): main text, the selected tab capsule and sent chat bubbles.
- **Ash** (#9C9A93): secondary text and field edges, 6.4:1 on Panel.
- **Ink Soft** (#4A4943): secondary text inside bone, 7.2:1.
- **Hairline** (#2A2E2B): panel edges and dividers.
- **Edge** (#3A3F3B): the outline of secondary and danger buttons.

### Named Rules
**The One Loud Colour Rule.** Neon green means go, live or verified; coral means missing or destructive. Secondary buttons are bone outlines, never green, so green on screen always means the one next step.

**The Edge Rule.** A control's boundary cannot rely on Panel against Obsidian alone. Fields carry a 1.5pt Ash edge; buttons and chips carry a Hairline or Edge outline.

## Typography

**Font:** Manrope (bundled variable font, SIL Open Font License; `DLChat/Design/Fonts`), through `Font.dl(...)`, which scales with Dynamic Type.
**Display and Count:** still SF Pro Rounded at fixed sizes with `minimumScaleFactor` (the teleprompter and the word total).

**Character:** Clean and a little technical, with soft geometric forms that stay legible at arm's length or under a pocket light.

### Hierarchy
- **Display** (bold, 54pt, tight): the three words being read aloud, one per line.
- **Count** (bold, 56pt, tabular digits): the live word total on Compose.
- **Title** (semibold, Title 2): messages and screen headings.
- **Body** (regular, Body): instructions and notes.
- **Label** (bold, Title 3 on buttons; semibold Headline elsewhere): button labels, group pill, progress.
- **Caps** (semibold, Footnote or Caption, uppercase, tracking 1.2): the Send / Receive / Chat tabs and the Chat status lines.

### Named Rules
**The System Text Rule.** All sizes except Display and Count follow Dynamic Type (`Font.custom(_:size:relativeTo:)`). Display shrinks with `minimumScaleFactor`, never truncates.

## Layout

A single column with 16pt side margins (20pt on long forms), 16pt between blocks and 12pt between side-by-side buttons. Side-by-side buttons stack vertically when text is large enough to truncate their labels. With the keyboard open, secondary controls and the result card collapse so the field, suggestions and entered words stay visible. The primary action pins to the bottom of the screen; content scrolls above it. The Send / Receive / Chat slider sits at the top under the group pill, which is at the top left. Safe areas are always respected and screens work with the keyboard open.

## Elevation & Depth

Flat. Depth comes from tonal steps: Night Slate field, Panel Slate panels, and nothing above that. The only lift is a press: a 3% scale-down with a spring over 200ms. No shadows, blur, or glass.

### Named Rules
**The Flat Rule.** Nothing casts a shadow. If a thing needs to stand out it gets Signal Green or a Haze Blue edge, not elevation.

## Shapes

Continuous rounded rectangles. Panels, buttons and fields use 22pt; word chips use 14pt; the group pill is a full capsule. Corners are generous so every control reads as a big, pressable object.

## Components

### Buttons
- **Shape:** 22pt continuous corners, 72pt minimum height, full width or split evenly.
- **Primary:** Signal Green fill with Night Slate bold Title 3 label. One per screen.
- **Secondary:** Panel Slate fill with Signal Green label.
- **Danger:** Panel Slate fill with Danger Coral label, used for wipe only.
- **Press / Disabled:** press scales to 97% on a 200ms spring. Disabled turns any button into a Panel Slate pill with soft ink and a hairline outline (no glow), legible but plainly not ready, and is announced as dimmed. Status text turns red only when a message will not go out; waiting is quiet. In-progress shows a label change, not a spinner.

### Word chips
- **Style:** Panel Slate fill, 14pt corners, 48pt height, Console White semibold callout.
- **Missing:** Danger Coral label and a 2pt Danger Coral edge, labelled "?" and announced as "word N missing".

### Fields
- **Style:** Panel Slate fill, 22pt corners, 18pt padding, Title 2 text, minimum 140pt tall for messages.
- **Focus:** Signal Green 2pt edge. At rest: 1.5pt Haze Blue edge (Edge Rule).

### Navigation
- A three-segment slider at the top (Send, Receive, Chat): the selected segment is a Console White capsule with Night Slate text that slides between segments, so green stays reserved for the primary action. The group pill (a capsule, 48pt, person-group icon, no lock) sits at top left and opens group setup as a sheet. No tab bar. Settings puts controls first and keeps the protected / not-protected explanation in a collapsed section. Only the capsule animates when switching; the screen below swaps at once. Receive puts the word field directly under the result; Listen, Scan QR, Nearby and History sit below the word controls and hide while typing.

### Hold-to-wipe
A Panel Slate button with a Danger Coral label. Pressing and holding for 3 seconds fills it left to right and then wipes with a warning haptic; releasing early cancels. VoiceOver gets a "Wipe everything now" action, because holding is a gesture.

### Teleprompter (signature)
One group of three words at Display size, centered, with a progress bar and count at the top and Back/Next at the bottom. The group slides in from the trailing edge and the previous one fades out in 250ms; Reduce Motion uses a crossfade.

## Do's and Don'ts

### Do:
- **Do** keep one Signal Green primary action per screen.
- **Do** make every tappable control at least 48pt, primary actions 72pt.
- **Do** put a visible edge on text fields (Haze Blue, 1.5pt).
- **Do** give every gesture a button alternative.
- **Do** keep copy plain and short: say what is protected and what is not.

### Don't:
- **Don't** use green or coral as decoration.
- **Don't** add shadows, gradients, glass or blur.
- **Don't** hide the wipe action or make it a one-tap.
- **Don't** use Hairline to define the edge of a control.
- **Don't** call anything "secure", "unbreakable" or "military-grade" in copy.
