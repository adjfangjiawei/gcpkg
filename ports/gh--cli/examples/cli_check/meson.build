project('gh_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gh', required: false),
]
executable('gh_cli_check', ['main.c'], dependencies: deps, install: true)
