project('lz4_compress_decompress', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('lz4', required: false),
]
executable('lz4_compress_decompress', ['main.c'], dependencies: deps, install: true)
