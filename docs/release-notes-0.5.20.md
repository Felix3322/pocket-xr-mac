# Pocket XR for Mac 0.5.20

- **PC screens no longer get stuck reconnecting.** With this Mac as the computer, a PC screen could fail to start and
  then cycle between "lost connection" and "starting control stream" for good. Its stream ports (50998 to 51000 for
  the default screen) sit where macOS hands out temporary ports to any program, so one could be taken for a moment.
  The host now picks a free port when that happens, cleans up a failed start, and starts afresh on the next try.

**Found and proven with Pocket XR for Windows.** The same fix here is compiled on an Intel MacBook Air; not yet tried
with a phone.

Everything else is as in 0.5.19.

## Install

Download `PocketXR-Mac-0.5.20.zip`, unzip it and move **Pocket XR** to Applications. One app for Intel and Apple
Silicon, signed with a Developer ID and notarised by Apple.

Pocket XR is a community project, not made by or affiliated with XREAL or VITURE.
