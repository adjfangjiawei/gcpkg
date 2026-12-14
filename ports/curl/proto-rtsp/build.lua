local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-rtsp", lib_name = "curl_proto_rtsp", cmake_package = "curl_proto_rtsp", cmake_target = "CURL::proto_rtsp", pc_name = "curl_proto_rtsp", description = "curl atomic RTSP/RTMP streaming protocol" }
