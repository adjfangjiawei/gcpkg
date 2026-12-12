project('libevent_all_modules_demo', 'c')
deps = [
  dependency('libevent_openssl'),
  dependency('libevent_pthreads'),
  dependency('libevent_extra'),
  dependency('libevent_core'),
]
executable('libevent_all_modules_demo', 'src/main.c', dependencies: deps, install: true)
