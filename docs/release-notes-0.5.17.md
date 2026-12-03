# Pocket XR for Mac 0.5.17

- **Sharper text on smaller screens.** A screen drawn smaller in the glasses than its own pixels (Steady mode under
  100 %, three screens in a row, or a smaller or further screen) used to lose most of its pixels, so text broke up. Each
  glasses pixel now averages every screen pixel it covers. Screens drawn at their size or larger look as before.
- **A ring shows where the pointer lands.** Each time the pointer moves onto a floating screen from your Mac's own
  screen, a ring in the glasses closes in on it. Control-Option-P (pointer to the screen you look at) and a click on
  the control panel's map show it too.
- **This Mac's screen in the glasses.** Settings, Space, Screens, off by default: one more screen, to the left of the
  others, showing your Mac's own screen as it is. Handy when the laptop's screen is hard to read: everything on it can
  be read in the glasses without moving apps over. With Pocket mode on it shows black, as the Mac's screen does.

**Not yet tried with glasses.** Compiled on an Intel MacBook Air and the core checks pass. If you try it, please say
whether text looks better and whether the ring and your Mac's screen show where you expect.

Text still not sharp enough? Settings, Space, Screens: **Text size** 125 % or 150 % draws everything larger and HiDPI
without making the screens wider; **Sharper text** gives each screen twice the pixels, which the new sampling now uses.

Everything else is as in 0.5.16.

## Thanks

- A Reddit user with an XREAL Aura and a MacBook Pro M3 Pro, for the report.

## Install

Download `PocketXR-Mac-0.5.17.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
