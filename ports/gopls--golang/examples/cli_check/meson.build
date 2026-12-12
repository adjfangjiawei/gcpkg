project('gopls_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gopls', required: false),
]
executable('gopls_cli_check', ['main.c'], dependencies: deps, install: true)
