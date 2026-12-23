"""Run from godot/. Python 3.10+, standard library. Logs stay outside the project."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess

CASES = ["mixed", "special", "reserve", "tower.ballista", "tower.cannon",
         "tower.generator", "tower.brazier", "tower.frost"]
TRAITS = ["shell", "scatter", "escort", "cocoon", "dash", "molt"]
SEEDS = range(100)
PARTS = range(0, 100, 20)


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def run_command(job):
    name, script, *args = job
    cmd = [os.environ.get("GODOT", "godot"), "--headless", "--script",
           f"tests/act31/{script}.gd", "--", *map(str, args)]
    with (directory / (name + ".log")).open("wb") as stream:
        subprocess.run(cmd, check=True, stdout=stream, stderr=subprocess.STDOUT, timeout=1800)


def read(name):
    lines = (directory / (name + ".log")).read_text(encoding="utf-8").splitlines()
    check(not any("ERROR:" in line for line in lines), f"{name}: engine errors")
    rows = [json.loads(line) for line in lines if line.startswith("{")]
    invalid = [r for r in rows if r.get("error")]
    check(not invalid, f"{name}: {len(invalid)} invalid, first {invalid[:1]}")
    return rows


def table(title, header):
    print(f"\n## {title}\n")
    print("|", " | ".join(header.split()), "|")
    print("|" + "---|" * len(header.split()))


def line(*values):
    print("|", " | ".join(map(str, values)), "|")


def campaigns():
    table("Кампании", "Политика До_выбора Ветви Волна_10 Победы Страж Низкий Средний Высокий Без_потерь")
    by_key = {}
    for case in CASES:
        rows = read(case)
        check({r["seed"] for r in rows} == set(SEEDS), case)
        for seed in SEEDS:
            group = [r for r in rows if r["seed"] == seed]
            risks = sorted(r["risk"] for r in group)
            check(risks == [0, 1, 2] or (case.startswith("tower.") and risks == [-1]
                  and group[0]["hp"] == 0 and group[0]["wave"] <= 5), (case, seed))
            check(len({(r["hp5"], r["reward"]) for r in group}) == 1, "prefix")
            for r in group:
                check(r["policy"] == case and (r["wave"] != 10 or r["cards"] == 15), r)
                by_key[case, seed, r["risk"]] = r
        branches = [r for r in rows if r["risk"] >= 0]
        kills = [sum(r["killed"] for r in branches if r["risk"] == i) for i in range(3)]
        line(case, len(rows)-len(branches), len(branches), sum(r["wave"]==10 for r in branches),
             sum(r["survived"] for r in branches), sum(kills), *kills, sum(r["hp"]==15 for r in branches))
    table("Что предложил рой", "Политика " + " ".join(TRAITS))
    for case in CASES:
        counts = Counter(r["pair"].split("/")[-1] for r in by_key.values() if r["policy"] == case)
        line(case, *(counts[k] for k in TRAITS))
    return by_key


def stats(group):
    return [sum(r[k] for r in group) for k in ("loss", "leaks", "hits", "plates")] + [
        "%.2f" % (sum(r[k] for r in group)/len(group)) for k in ("heavy", "furthest")]


def compare(rows, lab):
    arms = ["base", "blind", "A", "B"] if lab else ["base", "blind", "target"]
    factors = [1, 2, 3] if lab else [1, 2]
    table("Стенд" if lab else "Резерв", "Мутация HP Вариант N Урон Прорывы Попадания Пластины Тяжёлые Все Без_мутации Лучше Хуже")
    for key in TRAITS:
        subset = [r for r in rows if r["mutation"] == key]
        if not subset:
            check(not lab, key)
            continue
        for factor in factors:
            lookup = {(r["seed"], r["risk"], r["arm"], r["neutral"]): r
                      for r in subset if r["factor"] == factor}
            ids = sorted({k[:2] for k in lookup})
            check(len(lookup)==len(ids)*len(arms)*2 and ids, key)
            for arm in arms:
                group = [lookup[i+(arm, False)] for i in ids]
                neutral = [lookup[i+(arm, True)] for i in ids]
                diffs = Counter()
                for i, r in zip(ids, group):
                    delta = r["loss"] - lookup[i+("blind", False)]["loss"]
                    diffs[(delta > 0) - (delta < 0)] += 1
                line(key, factor, arm, len(ids), *stats(group), sum(r["loss"] for r in neutral), diffs[-1], diffs[1])


def report():
    print("# Измерения первого акта · #31 · сиды 0–99")
    print("\nОшибок проверки нет. [Методика, единицы и ограничения](README.md).")
    index = campaigns()
    paired = [r for part in PARTS for r in read(f"paired{part}")]
    check(len(paired)==len({(r["seed"],r["risk"]) for r in paired})==300, "paired")
    rows = []
    for r in paired:
        branch = index["reserve", r["seed"], r["risk"]]
        check(branch["pair"]==r["pair"] and branch["reward"]==r["reward"] and len(r["rows"])==12, r)
        for m in r["rows"]:
            rows.append(dict(m, seed=r["seed"], risk=r["risk"], mutation=r["pair"].split("/")[-1]))
    compare(rows, False)
    lab = read("control")
    check(len(lab)==432 and all(r["mutation"] in TRAITS for r in lab), "control")
    compare(lab, True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--read", action="store_true", help="reuse completed logs")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    directory = args.directory
    if not args.read:
        directory.mkdir(parents=True, exist_ok=True)
        jobs = [(case, "batch", case, 0, 100) for case in CASES]
        jobs += [(f"paired{i}", "paired", "reserve", i, 20) for i in PARTS]
        jobs.append(("control", "control"))
        with ThreadPoolExecutor(args.jobs) as executor:
            list(executor.map(run_command, jobs))
    report()
