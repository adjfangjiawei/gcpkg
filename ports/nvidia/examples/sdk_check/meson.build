project('nvidia_sdk_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('nvidia', required: false),
]
executable('nvidia_sdk_check', ['main.c'], dependencies: deps, install: true)
