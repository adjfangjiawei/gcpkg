-- abseil/strings -- atomic Abseil strings component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "strings",
    target_filter = "exclude_cord",
    description = "Abseil atomic strings core library (string_view, StrCat, StrSplit, StrFormat)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/meta", "abseil/memory", "abseil/numeric", "abseil/types" },
}
