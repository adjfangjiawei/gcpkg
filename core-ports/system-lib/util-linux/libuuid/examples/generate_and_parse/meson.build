project('util_linux_libuuid_generate_and_parse', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('util-linux-libuuid', required: false),
]
executable('util_linux_libuuid_generate_and_parse', ['main.c'], dependencies: deps, install: true)
