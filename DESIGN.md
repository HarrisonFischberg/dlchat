---
name: DLChat
description: A glove-friendly radio console for sending and reading private messages as spoken words.
colors:
  night-slate: "#11161C"
  panel-slate: "#1C242E"
  hairline: "#384554"
  console-white: "#EDF2F7"
  haze-blue: "#A3B3C4"
  signal-green: "#40D685"
  danger-coral: "#FF7366"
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
    fontFamily: "SF Pro Rounded"
    fontSize: "Title 2 (22pt, scales)"
    fontWeight: 600
  body:
    fontFamily: "SF Pro Rounded"
    fontSize: "Body (17pt, scales)"
    fontWeight: 400
  label:
    fontFamily: "SF Pro Rounded"
    fontSize: "Headline (17pt, scales)"
    fontWeight: 600
rounded:
  chip: "14pt"
  panel: "22pt"
  pill: "9999pt"
spacing:
  xs: "8pt"
  sm: "12pt"
  md: "16pt"
  lg: "20pt"
components:
  button-primary:
    backgroundColor: "{colors.signal-green}"
    textColor: "{colors.night-slate}"
    rounded: "{rounded.panel}"
    height: "72pt"
  button-secondary:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.signal-green}"
    rounded: "{rounded.panel}"
    height: "72pt"
  button-danger:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.danger-coral}"
    rounded: "{rounded.panel}"
    height: "72pt"
  word-chip:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.console-white}"
    rounded: "{rounded.chip}"
    height: "48pt"
  word-chip-missing:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.danger-coral}"
    rounded: "{rounded.chip}"
    height: "48pt"
  field:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.console-white}"
    rounded: "{rounded.panel}"
    padding: "18pt"
  group-pill:
    backgroundColor: "{colors.panel-slate}"
    textColor: "{colors.console-white}"
    rounded: "{rounded.pill}"
    height: "48pt"
---

# Design System: DLChat

## Overview

**Creative North Star: "The Radio Console"**

DLChat looks and behaves like a well-made handset: one unmistakable action per screen, large rounded controls, and nothing that needs a second look. It is used in the dark, outdoors, with one hand busy holding a radio, often by someone stressed. The system removes decisions rather than adding polish.

Everything sits on a deep slate field. Content lives on slightly lighter rounded panels. A single green says "do this" and a single coral says "something is wrong or destructive". Type is rounded and heavy enough to read at arm's length. Motion is short and physical and never decorates.

**Key Characteristics:**
- One primary action per screen, at the bottom, in reach of a thumb.
- Controls are at least 48pt, primary actions 72pt, so gloves work.
- Dark only in v1 (a deliberate choice for night use). The app forces the dark appearance; a light theme is a later decision.
- Words are the content: when a word is being read aloud it is shown at display size.
- No decoration: no gradients, no glass, no shadows.

## Colors

A cool slate field with one green and one coral, each with exactly one meaning.

### Primary
- **Signal Green** (#40D685): the single primary action on a screen, progress, and "verified" states. Contrast on Night Slate 9.7:1; Night Slate text on it 9.7:1.

### Secondary
- **Danger Coral** (#FF7366): a missing word and anything destructive (wipe). Contrast on Night Slate 6.8:1, on Panel Slate 5.9:1.

### Neutral
- **Night Slate** (#11161C): the screen background.
- **Panel Slate** (#1C242E): panels, fields, chips and secondary buttons.
- **Console White** (#EDF2F7): main text, 16.1:1 on Night Slate.
- **Haze Blue** (#A3B3C4): secondary text, 8.5:1 on Night Slate and 7.3:1 on Panel Slate.
- **Hairline** (#384554): reserved for dividers. At 1.9:1 on Night Slate it is not enough to mark the edge of a control.

### Named Rules
**The One Meaning Rule.** Green means go or verified; coral means missing or destructive. Neither is ever used as decoration, and they never appear as equals on the same control.

**The Edge Rule.** A control's boundary cannot rely on Panel Slate against Night Slate alone (about 1.15:1). Text fields and any control without a filled label carry a 1.5pt Haze Blue edge.

## Typography

**Display Font:** SF Pro Rounded (system, `design: .rounded`)
**Body Font:** SF Pro Rounded
**Label/Mono Font:** none; digits use `monospacedDigit()` where they change live.

**Character:** Friendly and sturdy, not technical. Rounded forms stay legible when a phone is held at arm's length or in a pocket light.

### Hierarchy
- **Display** (bold, 54pt, tight): the three words being read aloud, one per line.
- **Count** (bold, 56pt, tabular digits): the live word total on Compose.
- **Title** (semibold, Title 2): messages and screen headings.
- **Body** (regular, Body): instructions and notes.
- **Label** (semibold, Headline): button labels, group pill, progress.

### Named Rules
**The System Text Rule.** All sizes except Display and Count are system text styles so they follow Dynamic Type. Display shrinks with `minimumScaleFactor`, never truncates.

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
- **Press / Disabled:** press scales to 97% on a 200ms spring. Disabled drops to 40% opacity and is announced as dimmed. In-progress shows a label change, not a spinner.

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
