project('brotli_dec_decompress_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('brotli-dec', required: false),
]
executable('brotli_dec_decompress_check', ['main.c'], dependencies: deps, install: true)
