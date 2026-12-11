# Pocket XR for Mac 0.5.24

- **Text size and Sharper text work after a restart on Intel Macs.** On a 2019 Intel MacBook Pro, choosing Text size
  125% and pressing Restart left split, clipped screens that did not follow the head, and a black area on the Mac's
  own screen after unplugging (issue #33). Restart now waits for the old copy to quit before the new one opens, and
  the screens are laid out and captured at the size macOS really gave them. Tried with an XREAL Aura on Mike's Intel
  MacBook Air: 125% and Restart gave two whole screens in both eyes with head tracking, and nothing was left on the
  Mac's screen after unplugging.
- **Fewer blinks when the glasses are plugged in.** A replug restarts Pocket XR straight away, the screens are
  arranged once instead of twice, and there is no extra refresh rate switch on the way to 3D. Your Mac's own screen
  also keeps its resolution after the glasses are plugged in. Mike noticed this with his Aura. Tried with it. Most of
  the remaining blinks and the wait come from macOS and from the glasses switching into 3D, so expect a few still.
- **VITURE Pro 2 head tracking.** The Pro 2 is recognised as its own model, with its own sensor directions and
  field of view. From aaaldo, who measured it on a Pro 2 (PR 44).
- **Three taps no longer switch the view by default.** A double tap that caught a third jolt could change the view
  by accident. Turn it back on in Settings, Head tracking. From aaaldo (PR 46). Not yet tried with glasses.
- **The head gauge shows your head as you see it.** In Settings, Head tracking the compass now turns the right way,
  roll is shown, and it reads the same in Body Anchor and Smooth Follow. From aaaldo (PR 47). Not yet tried with
  glasses.
- **Smooth Follow speed.** A new setting from 1% to 100% so the screens come back in front more gently. 100% is how
  it was before. From aaaldo (PR 50). Not yet tried with glasses.

If something looks wrong, Help, Send logs to Mike makes a zip of the log to send.

## Install

Download `PocketXR-Mac-0.5.24.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
