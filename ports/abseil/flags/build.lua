-- abseil/flags -- atomic Abseil flags component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "flags",
    description = "Abseil atomic command-line flags library (ABSL_FLAG, ParseCommandLine)",
    dependencies = { "abseil/headers", "abseil/algorithm", "abseil/base", "abseil/container", "abseil/meta", "abseil/numeric", "abseil/strings", "abseil/synchronization", "abseil/types", "abseil/utility" },
}
