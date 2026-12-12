project('zlib_compress_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('zlib', required: false),
]
executable('zlib_compress_roundtrip', ['main.c'], dependencies: deps, install: true)
