project('micro_ecc_ecdh_and_ecdsa', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('micro-ecc'),
]
executable('micro_ecc_ecdh_and_ecdsa', ['src/main.c'], dependencies: deps, install: true)
