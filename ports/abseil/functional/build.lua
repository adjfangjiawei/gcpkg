-- abseil/functional -- atomic Abseil functional component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "functional",
    header_only = true,
    description = "Abseil atomic functional header library (FunctionRef, AnyInvocable, bind_front)",
    dependencies = { "abseil/headers", "abseil/base", "abseil/meta", "abseil/utility" },
}
