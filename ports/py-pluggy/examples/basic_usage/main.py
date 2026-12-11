import pluggy

hookspec = pluggy.HookspecMarker("demo")
hookimpl = pluggy.HookimplMarker("demo")

class Spec:
    @hookspec
    def compute(self, x): pass

class Impl:
    @hookimpl
    def compute(self, x): return x * 2

pm = pluggy.PluginManager("demo")
pm.add_hookspecs(Spec)
pm.register(Impl())
assert pm.hook.compute(x=21) == [42]
print("py-pluggy ok")
