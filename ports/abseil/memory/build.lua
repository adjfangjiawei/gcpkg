-- abseil/memory -- atomic Abseil memory component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "memory",
    header_only = true,
    description = "Abseil atomic memory utilities header library (WrapUnique, pointer traits)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/meta" },
}
