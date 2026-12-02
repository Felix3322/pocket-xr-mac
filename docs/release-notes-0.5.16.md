# Pocket XR for Mac 0.5.16

- **Head tracking for first generation VITURE glasses.** The VITURE Pro XR, Pro, Luma, Luma Pro and Luma XR speak an
  older protocol than the Beast, and the Mac only spoke the Beast's, so these glasses sent no motion. Pocket XR now
  speaks theirs, as Pocket XR for Android does. Turn on **Head tracking for XREAL Air and VITURE (USB HID)** in
  Settings, and allow Pocket XR under Privacy & Security, **Input Monitoring** if macOS asks.
- If no head tracking comes, the glasses report (control panel) says which HID interfaces it used and whether the
  glasses answered.

**Untested on a Mac:** the project has no first generation VITURE glasses. The same reader works on Android with a
Luma XR. If you try it, please say whether it tracks and whether looking up and down goes the right way.

Everything else is as in 0.5.15.

## Thanks

- A Reddit user with a VITURE Pro XR, for the report.

## Install

Download `PocketXR-Mac-0.5.16.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
