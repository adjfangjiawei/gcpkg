project('hdparm_version_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('hdparm', required: false),
]
executable('hdparm_version_check', ['src/main.c'], dependencies: deps, install: true)
