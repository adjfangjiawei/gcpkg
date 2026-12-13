project('yasm_version_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('yasm', required: false),
]
executable('yasm_version_check', ['main.c'], dependencies: deps, install: true)
