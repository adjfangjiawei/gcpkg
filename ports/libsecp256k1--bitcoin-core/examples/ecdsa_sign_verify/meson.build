project('libsecp256k1_ecdsa_sign_verify', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('libsecp256k1', required: false),
]
executable('libsecp256k1_ecdsa_sign_verify', ['main.c'], dependencies: deps, install: true)
