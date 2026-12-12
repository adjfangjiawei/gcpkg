-- abseil/headers -- L0 canonical Abseil headers + pinned options.h ABI + absl::headers.
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return absl.headers_port()
