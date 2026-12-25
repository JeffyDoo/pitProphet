#!/usr/bin/env python3
from concurrent.futures import ThreadPoolExecutor
import json
import math
import shlex
import sys
import urllib.error
import urllib.request

tmp_path = sys.argv[1]
with open(tmp_path, "r") as f:
    text = f.read()

lines = text.splitlines()
cmd = lines[0]

def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "pitProphet"})
    try:
        response = urllib.request.urlopen(req, timeout=5)
        raw_bytes = response.read()
        data = json.loads(raw_bytes)
        return data, ""
    except urllib.error.HTTPError as e:
        if e.code == 429:
            return None, "Rate limit exceeded: please request slower in the future"
        if e.code == 404:
            return None, "not_found"
        if e.code >= 500:
            return None, "FTCScout API temporarily unavailable"
        return None, "HTTP error " + str(e.code)
    except (urllib.error.URLError, TimeoutError):
        return None, "Network offline or unreachable"

def flatten_to_arrays(obj, base_name, slot, out_lines):
    if isinstance(obj, dict):
        for key in obj:
            val = obj[key]
            next_name = base_name + "_" + str(key)
            flatten_to_arrays(val, next_name, slot, out_lines)
    elif isinstance(obj, list):
        out_lines.append(base_name + "_LEN[" + str(slot) + "]=" + str(len(obj)))
        idx = 0
        for item in obj:
            sub_slot = (slot * 100) + idx
            flatten_to_arrays(item, base_name + "_ITEM", sub_slot, out_lines)
            idx = idx + 1
    elif obj is not None:
        safe_val = shlex.quote(str(obj))
        out_lines.append(base_name + "[" + str(slot) + "]=" + safe_val)

# Mode A: Floating-point math helper for match prediction
if cmd == "math":
    red_score = float(lines[1])
    blue_score = float(lines[2])
    dev0 = float(lines[3])
    dev1 = float(lines[4])
    dev2 = float(lines[5])
    dev3 = float(lines[6])

    diff = abs(red_score - blue_score)
    sum_sq = (dev0 ** 2) + (dev1 ** 2) + (dev2 ** 2) + (dev3 ** 2)
    sig = math.sqrt(sum_sq / 2)
    if sig < 5.0:
        sig = 5.0

    z = diff / sig
    p = 1 / (1 + math.exp(-1.702 * z))
    conf = int((p * 100) + 0.5)
    if conf > 95:
        conf = 95
    if conf < 50:
        conf = 50

    if round(red_score, 1) > round(blue_score, 1):
        winner = "Red"
    elif round(blue_score, 1) > round(red_score, 1):
        winner = "Blue"
    else:
        winner = "Tie"

    with open(tmp_path, "w") as f:
        f.write("DIFF=" + f"{diff:.1f}" + "\n")
        f.write("CONF=" + str(conf) + "\n")
        f.write("WINNER=" + winner + "\n")
    exit(0)

# Mode B: Fetch all URLs provided by Bash concurrently
urls = lines[1:]
with ThreadPoolExecutor() as pool:
    raw = list(pool.map(fetch, urls))

if cmd == "test":
    dump_list = []
    for item in raw:
        dump_list.append(item[0])
    print(json.dumps(dump_list, indent=2))
    exit(0)

# Flatten every HTTP response into Bash array slots: R_...[0], R_...[1], etc.
out_lines = []
idx = 0
for pair in raw:
    data = pair[0]
    err = pair[1]
    if err:
        out_lines.append("R_ERR[" + str(idx) + "]=" + shlex.quote(err))
    else:
        out_lines.append("R_ERR[" + str(idx) + "]=''")
        flatten_to_arrays(data, "R", idx, out_lines)
    idx = idx + 1

with open(tmp_path, "w") as f:
    for line in out_lines:
        f.write(line + "\n")
