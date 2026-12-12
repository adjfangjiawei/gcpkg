-- abseil/cleanup -- atomic Abseil cleanup component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "cleanup",
    header_only = true,
    description = "Abseil atomic RAII scope cleanup header library (absl::MakeCleanup)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/utility" },
}
