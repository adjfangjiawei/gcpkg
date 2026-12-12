-- abseil/cord -- atomic Abseil cord component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "cord",
    subdir = "strings",
    target_filter = "only_cord",
    description = "Abseil atomic Cord rope-string library (absl::Cord, cord_internal, cordz)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/crc", "abseil/debugging", "abseil/functional", "abseil/memory", "abseil/meta", "abseil/numeric", "abseil/profiling", "abseil/strings", "abseil/synchronization", "abseil/time", "abseil/types", "abseil/utility" },
}
