project('enet_loopback_host', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('enet', required: false),
]
executable('enet_loopback_host', ['src/main.c'], dependencies: deps, install: true)
