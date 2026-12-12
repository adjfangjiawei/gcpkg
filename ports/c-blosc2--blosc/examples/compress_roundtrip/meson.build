project('c_blosc2_compress_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('c-blosc2', required: false),
]
executable('c_blosc2_compress_roundtrip', ['main.c'], dependencies: deps, install: true)
