import colorama

colorama.init(autoreset=True)
s = colorama.Fore.GREEN + "ok" + colorama.Style.RESET_ALL
assert "ok" in s
print("py-colorama ok")
