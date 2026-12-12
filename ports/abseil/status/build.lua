-- abseil/status -- atomic Abseil status component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "status",
    description = "Abseil atomic status library (absl::Status, absl::StatusOr)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/container", "abseil/cord", "abseil/debugging", "abseil/functional", "abseil/memory", "abseil/meta", "abseil/strings", "abseil/types", "abseil/utility" },
}
