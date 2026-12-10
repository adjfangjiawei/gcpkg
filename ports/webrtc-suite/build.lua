-- webrtc-suite -- umbrella meta-port composing all atomic webrtc components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "webrtc-suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "Modular Chromium WebRTC umbrella composing 11 atomic WebRTC components",
    dependencies = { "webrtc-rtc-base" },
}
