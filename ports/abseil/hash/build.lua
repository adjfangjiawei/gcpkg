-- abseil/hash -- atomic Abseil hash component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "hash",
    description = "Abseil atomic hash library (absl::Hash, CityHash, LowLevelHash)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/functional", "abseil/meta", "abseil/numeric", "abseil/strings", "abseil/types", "abseil/utility" },
}
