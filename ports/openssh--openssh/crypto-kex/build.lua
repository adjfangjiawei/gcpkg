return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "crypto-kex",
    lib_name = "ssh_kex",
    sources = {
        "sshkey.c", "ssh-rsa.c", "ssh-dss.c", "ssh-ecdsa.c", "ssh-ecdsa-sk.c",
        "ssh-ed25519.c", "ssh-ed25519-sk.c", "ed25519.c", "smult_curve25519_ref.c", "hash.c",
        "cipher.c", "cipher-aes.c", "cipher-aesctr.c", "rijndael.c",
        "chacha.c", "poly1305.c", "cipher-chachapoly.c", "cipher-chachapoly-libcrypto.c",
        "mac.c", "hmac.c", "umac.c", "umac128.c", "digest-openssl.c", "digest-libc.c",
        "dh.c", "moduli.c", "entropy.c",
        "kex.c", "kex-names.c", "kexdh.c", "kexgex.c", "kexecdh.c", "kexc25519.c",
        "kexgexc.c", "kexgexs.c", "kexsntrup761x25519.c", "kexmlkem768x25519.c",
        "sntrup761.c", "kexgen.c",
        "ssh-xmss.c", "sshkey-xmss.c", "xmss_commons.c", "xmss_fast.c",
        "xmss_hash.c", "xmss_hash_address.c", "xmss_wots.c",
    },
})
