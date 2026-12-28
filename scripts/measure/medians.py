"""medians.py DIR: the median over the runs, old next to new."""
import collections, pathlib, re, statistics, sys

folder = pathlib.Path(sys.argv[1])


def read(kind, side):
    got = collections.defaultdict(list)
    path = folder / f"{kind}-{side}.txt"
    for line in path.read_text().splitlines() if path.exists() else []:
        name = line.split(" ")[0]
        for key, value in re.findall(r"(total|cpu|median)=(\d+)", line):
            got[name if kind == "work" else kind, key].append(int(value))
    return got


for kind in ("idle", "layers", "work"):
    old, new = read(kind, "old"), read(kind, "new")
    for what in new:
        a, b = old.get(what, []), new[what]
        say = lambda x: f"{statistics.median(x):>9.0f} ({min(x)}-{max(x)}, n={len(x)})" if x else "-"
        print(f"{what[0]:<14}{what[1]:<8}{say(a):<34}{say(b)}")
