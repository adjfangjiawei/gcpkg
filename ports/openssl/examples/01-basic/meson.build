project('openssl_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('openssl', required: false),
]
executable('openssl_01_basic', ['src/main.c'], dependencies: deps, install: true)
