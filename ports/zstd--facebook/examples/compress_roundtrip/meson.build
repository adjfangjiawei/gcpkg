project('zstd_compress_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('zstd', required: false),
]
executable('zstd_compress_roundtrip', ['main.c'], dependencies: deps, install: true)
