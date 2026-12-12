project('brotli_enc_compress_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('brotli-enc', required: false),
]
executable('brotli_enc_compress_check', ['main.c'], dependencies: deps, install: true)
