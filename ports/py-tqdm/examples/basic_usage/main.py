from tqdm import tqdm

total = sum(tqdm(range(10), disable=True))
assert total == 45
print("py-tqdm ok:", total)
