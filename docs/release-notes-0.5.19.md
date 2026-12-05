# Pocket XR for Mac 0.5.19

- **VITURE glasses' cameras are found, the right way round.** A VITURE Luma Ultra's camera never showed up as
  **Glasses camera**: it carries its camera maker's USB id, not VITURE's, and no glasses name. Picked as a USB camera
  instead, it was treated like a webcam facing you and mirrored, so your right hand showed as the left. Pocket XR now
  knows VITURE's cameras by their USB ids, as VITURE's own software does (the Luma Pro, Luma Cyber and Luma Ultra's, and
  the Beast's), takes them as the glasses camera, and keeps the picture the right way round. Reported by corvusmod
  ([#21](https://github.com/pocket-xr/pocket-xr-mac/issues/21)).
- For VITURE head tracking, turn on **Head tracking for XREAL Air and VITURE (USB HID)** in Settings.

**Not yet tried with VITURE glasses.** Compiled on an Intel MacBook Air and the core checks pass.

Everything else is as in 0.5.18.

## Install

Download `PocketXR-Mac-0.5.19.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
