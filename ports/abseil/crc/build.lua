-- abseil/crc -- atomic Abseil crc component port (lean single-module CMake build).
-- Supported upstream range: Abseil LTS 20230802.0 .. 20269999.0.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return absl.module_port {
    mod = "crc",
    description = "Abseil atomic CRC32C hardware-accelerated checksum library",
    dependencies = { "abseil/headers", "abseil/base", "abseil/memory", "abseil/numeric", "abseil/strings" },
}
