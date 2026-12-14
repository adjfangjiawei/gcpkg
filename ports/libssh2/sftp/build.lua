local common = load_local("../_common.lua")
return common.atom {
    atom_name = "sftp",
    lib_name = "ssh2_sftp",
    cmake_package = "libssh2_sftp",
    cmake_target = "libssh2::sftp",
    pc_name = "libssh2_sftp",
    description = "libssh2 atomic SFTP subsystem component",
}
