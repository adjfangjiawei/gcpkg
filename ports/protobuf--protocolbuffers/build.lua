-- Pure build procedure for protobuf--protocolbuffers umbrella (all static metadata in features.yaml).
local util = require("gcpkg.util")
local pb = load_local("_common.lua")
return pb.umbrella_port()
