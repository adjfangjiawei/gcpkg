project('openssl_ssl_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('openssl-ssl', required: false),
]
executable('openssl_ssl_01_basic', ['src/main.c'], dependencies: deps, install: true)
