project('keyutils_lib_keyring_version', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('keyutils-lib', required: false),
]
executable('keyutils_lib_keyring_version', ['src/main.c'], dependencies: deps, install: true)
