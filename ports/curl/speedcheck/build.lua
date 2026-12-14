local common = load_local("../_common.lua")
return common.atom {
    atom_name = "speedcheck",
    lib_name = "curl_speedcheck",
    cmake_package = "curl_speedcheck",
    cmake_target = "CURL::speedcheck",
    pc_name = "curl_speedcheck",
    description = "curl atomic transfer rate limiting and progress meter",
}
