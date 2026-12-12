project('lm_sensors_lib_version_and_init', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('lm-sensors-lib', required: false),
]
executable('lm_sensors_lib_version_and_init', ['main.c'], dependencies: deps, install: true)
