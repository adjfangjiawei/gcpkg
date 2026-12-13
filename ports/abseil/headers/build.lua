-- abseil/headers -- L0 canonical Abseil headers + pinned options.h ABI + absl::headers.
local util = require("gcpkg.util")
local absl = load_local("../_common.lua")
return absl.headers_port()
