// MacBookPro15,1 T2 battery tuning (2026-12-16)
// Applied on Firefox startup (about:config -> user.js). Sync and normal
// browsing are kept; these stop background/muted media loops from keeping
// the iGPU and CPU awake, and avoid unnecessary motion/background work.
// Remove this file and restart Firefox to revert.

// Block all autoplay, including muted looping <video> (e.g. yazi-rs.github.io
// /features held a content process at ~30% of a core while screen was locked).
// 5 = block audio and video; blocking_policy=2 = click-to-play.
user_pref("media.autoplay.default", 5);
user_pref("media.autoplay.blocking_policy", 2);
user_pref("media.autoplay.allow-extension-background-pages", false);
user_pref("media.autoplay.block-event.enabled", true);
user_pref("media.block-autoplay-until-in-foreground", true);

// Ask sites that respect the standard media query to skip decorative motion
// (WebGL/CSS loops otherwise wake the compositor while reading).
user_pref("ui.prefersReducedMotion", 1);

// Make sure WebRender + VA-API video decode stay on the Intel iGPU.
user_pref("gfx.webrender.all", true);
user_pref("media.ffmpeg.vaapi.enabled", true);
user_pref("media.rdd-ffmpeg.enabled", true);

// Discard inactive tabs when memory is tight instead of swapping (16 GB).
user_pref("browser.tabs.unloadOnLowMemory", true);
