project('zlib_ng_compress_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('zlib-ng', required: false),
]
executable('zlib_ng_compress_roundtrip', ['main.c'], dependencies: deps, install: true)
