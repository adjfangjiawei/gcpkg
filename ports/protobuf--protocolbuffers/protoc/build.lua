-- Pure build procedure for protobuf--protocolbuffers/protoc (all static metadata in features.yaml).
local util = require("gcpkg.util")
local pb = load_local("../_common.lua")
return pb.module_port { mod = "protoc", lib_name = "protoc", cmake_target = "libprotoc" }
