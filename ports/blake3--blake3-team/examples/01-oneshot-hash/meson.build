project('blake3_01_oneshot_hash', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('blake3', required: false),
]
executable('blake3_01_oneshot_hash', ['src/main.c'], dependencies: deps, install: true)
