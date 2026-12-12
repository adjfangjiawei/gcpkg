-- abseil/debugging -- atomic Abseil debugging component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "debugging",
    description = "Abseil atomic debugging library (stacktrace, symbolize, demangle, leak_check)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/numeric", "abseil/strings" },
}
