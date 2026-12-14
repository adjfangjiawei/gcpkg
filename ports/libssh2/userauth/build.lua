local common = load_local("../_common.lua")
return common.atom {
    atom_name = "userauth",
    lib_name = "ssh2_userauth",
    cmake_package = "libssh2_userauth",
    cmake_target = "libssh2::userauth",
    pc_name = "libssh2_userauth",
    description = "libssh2 atomic SSH2 userauth component",
}
