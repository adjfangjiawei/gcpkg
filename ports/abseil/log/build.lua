-- abseil/log -- atomic Abseil log component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "log",
    description = "Abseil atomic structured logging library (ABSL_LOG, ABSL_CHECK, ABSL_VLOG)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/cleanup", "abseil/container", "abseil/debugging", "abseil/flags", "abseil/hash", "abseil/memory", "abseil/strings", "abseil/synchronization", "abseil/time", "abseil/types", "abseil/utility" },
}
