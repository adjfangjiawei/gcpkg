-- abseil/container -- atomic Abseil container component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "container",
    description = "Abseil atomic container library (flat_hash_map, flat_hash_set, btree_map, InlinedVector, FixedArray)",
    dependencies = { "abseil/headers", "abseil/algorithm", "abseil/base", "abseil/cord", "abseil/debugging", "abseil/hash", "abseil/memory", "abseil/meta", "abseil/numeric", "abseil/profiling", "abseil/strings", "abseil/synchronization", "abseil/time", "abseil/types", "abseil/utility" },
}
