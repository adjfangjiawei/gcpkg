local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-mqtt", lib_name = "curl_proto_mqtt", cmake_package = "curl_proto_mqtt", cmake_target = "CURL::proto_mqtt", pc_name = "curl_proto_mqtt", description = "curl atomic MQTT protocol" }
