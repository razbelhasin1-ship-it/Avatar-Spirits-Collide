# FOURFOLD: Clash of Wardens

An original offline 3D martial arts fighter for Android. Two thumbs, four elements,
one AI opponent.

## Install on your phone

1. Copy `fourfold-debug.apk` to the phone and tap it.
2. Android asks to allow installs from that app. Allow it, then tap Install.
3. Open **FOURFOLD**. It needs no account and no internet connection.

Needs Android 7.0 or newer on a 64-bit ARM phone.

## Controls

**Left thumb:** move. Flick up or down to sidestep, hold to circle, double-tap toward
or away to dash.

**Right thumb**

| Button | Action |
|---|---|
| Light, Heavy, Weave | Attacks. Hold toward or away on the left stick for other versions. |
| Guard | Hold to block. Slide down to crouch. Flick the stick toward to throw. |
| Four glyphs | Tap to change element. Touch a glyph and slide onto an attack to do both. |
| Round button | The Fourfold State, when its ring is full. Once per round. |

First combo to try as Juno: **Weave**, then toward + slide **Earth to Heavy**, then slide
**Air to Weave**, then slide **Fire to Heavy**.

## Build it yourself

Versions are pinned in `docs/TOOLCHAIN.md`.

    GODOT=/path/to/godot-4.8 tools/build_apk.sh

What is finished and what is not: `PROGRESS.md`.
