-- Pure build procedure for protobuf--protocolbuffers/lite (all static metadata in features.yaml).
local util = require("gcpkg.util")
local pb = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return pb.module_port { mod = "lite", lib_name = "protobuf-lite", cmake_target = "libprotobuf-lite" }
