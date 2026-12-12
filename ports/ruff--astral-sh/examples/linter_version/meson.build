project('ruff_linter_version', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('ruff', required: false),
]
executable('ruff_linter_version', ['main.c'], dependencies: deps, install: true)
