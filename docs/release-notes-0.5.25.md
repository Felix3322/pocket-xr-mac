# Pocket XR for Mac 0.5.25

- **Recenter brings the screen you're looking at to the middle.** Before, recenter put the middle of the whole row in
  front of you, which could be the gap between two screens. Now it centres the screen you're looking at, at its own
  height, and picks the nearest one if you're between screens. The recenter when Pocket XR starts only takes your
  heading, so the screens stay level even if you start it while looking down. The "Recentre follows head tilt"
  setting is gone because recenter now always goes to the screen you look at. If you recenter with your head
  tilted to one side the screens stay tilted until the next recenter. From aaaldo (PR 51). Not yet tried with
  glasses.
- **Motion sensor settings for each glasses model.** In Settings, Head tracking, turn on Show sensor settings to set
  yaw sensitivity, how far the view turns for a left or right head turn. You can also choose which sensor axis drives
  each direction, for glasses whose sensor isn't known yet. Pocket XR keeps the axes a real rotation, so they can't be
  set to a mirror image. Settings are kept per model and hidden by default. From aaaldo (PR 48). Not yet tried with
  glasses.

If something looks wrong, Help, Send logs to Mike makes a zip of the log to send.

## Install

Download `PocketXR-Mac-0.5.25.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
