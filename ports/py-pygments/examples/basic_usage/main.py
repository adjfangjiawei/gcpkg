from pygments import highlight
from pygments.lexers import PythonLexer
from pygments.formatters import TerminalFormatter

out = highlight("x = 1 + 2\n", PythonLexer(), TerminalFormatter())
assert len(out) > 0
print("py-pygments ok:", len(out), "chars")
