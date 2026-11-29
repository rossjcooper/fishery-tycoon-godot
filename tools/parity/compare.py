"""Compares the web and Godot daily snapshots. Prints the first day that differs.

Money must match to the penny and fish weights to 0.01lb (the Phase 1 goal);
anything bigger than floating point noise is also reported as drift.
Usage: python3 compare.py web.jsonl godot.jsonl
"""
import json
import sys

TOLERANCE = 1e-6


def close(a, b):
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) <= TOLERANCE * max(1.0, abs(a), abs(b))
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(close(x, y) for x, y in zip(a, b))
    return a == b


def main(web_path, godot_path):
    web = [json.loads(line) for line in open(web_path) if line.strip()]
    godot = [json.loads(line) for line in open(godot_path) if line.strip().startswith("{")]
    if len(web) != len(godot):
        print(f"Different number of days: web {len(web)}, godot {len(godot)}")
    for web_day, godot_day in zip(web, godot):
        for key in web_day:
            if not close(web_day[key], godot_day.get(key)):
                print(f"DIFFERENT on day {web_day['day']}, field '{key}':")
                print(f"  web:   {json.dumps(web_day[key])[:400]}")
                print(f"  godot: {json.dumps(godot_day.get(key))[:400]}")
                return 1
    last = web[-1]
    print(f"MATCH: {len(web)} days, final money £{last['money']:.2f}, {len(last['fish'])} fish, {len(last['shoals'])} shoals, reputation {last['rep']:.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
