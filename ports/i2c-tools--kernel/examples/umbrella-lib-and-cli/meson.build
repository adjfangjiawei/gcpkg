project('i2c_tools_umbrella_lib_and_cli', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('i2c-tools', required: false),
]
executable('i2c_tools_umbrella_lib_and_cli', ['src/main.c'], dependencies: deps, install: true)
