-- abseil/base -- atomic Abseil base component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "base",
    description = "Abseil atomic base library (config, spinlock, raw_logging, throw_delegate, strerror, scoped_set_env, poison)",
    dependencies = { "abseil/headers" },
}
