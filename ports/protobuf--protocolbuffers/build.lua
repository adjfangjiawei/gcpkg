-- Pure build procedure for protobuf--protocolbuffers umbrella (all static metadata in features.yaml).
local util = require("gcpkg.util")
local pb = gcpkg.sys.loadchunk(util.join(GCPKG_PORT_DIR, "_common.lua"))
return pb.umbrella_port()
