#!/usr/bin/env python3
from concurrent.futures import ThreadPoolExecutor
import json, urllib.error, urllib.request

API = "https://" + "api.ftcscout.org/rest/v1/teams"
lines = open("/tmp/data.txt").read().splitlines()
cmd, nums = lines[0], lines[1].split()
error = ""

def fetch(url):
    global error
    req = urllib.request.Request(url, headers={"User-Agent": "pitProphet"})
    try:
        return json.loads(urllib.request.urlopen(req, timeout=5).read())
    except urllib.error.HTTPError as e:
        if e.code == 429:
            error = "Rate limit exceeded: please request slower in the future"
        return None
    except (urllib.error.URLError, TimeoutError):
        error = "Network offline or unreachable"
        return None

with ThreadPoolExecutor() as pool:
    if cmd == "predict":
        urls = [u for n in nums for u in (f"{API}/{n}", f"{API}/{n}/quick-stats?season=2026", f"{API}/{n}/events/2026")]
        raw = list(pool.map(fetch, urls))
    else:
        base = f"{API}/{nums[0]}"
        team, stats, events, awards = pool.map(fetch, [base, f"{base}/quick-stats?season=2026", f"{base}/events/2026", f"{base}/awards?season=2026"])

if cmd == "test":
    print(json.dumps({"team": team, "stats": stats, "events": events, "awards": awards}, indent=2))
    exit(0)

with open("/tmp/data.txt", "w") as f:
    if error:
        f.write(f'ERROR="{error}"\n')
        exit(0)

    if cmd == "predict":
        for i, n in enumerate(nums):
            t, s, ev = raw[i*3 : i*3+3]
            if not t:
                f.write(f'ERROR="Team {n} not found"\n')
                exit(0)
            s_opr = round(s["tot"]["value"], 2) if s else 0
            auto = round(s["auto"]["value"], 2) if s else 0
            r_opr, dev, wr, pen = s_opr, 10.0, 0.5, 0
            played = [e for e in (ev or []) if e.get("stats") and e["stats"].get("qualMatchesPlayed", 0) >= 3]
            played.sort(key=lambda e: (e.get("start") or e.get("end") or "", e.get("updatedAt") or ""))
            if played:
                st = played[-1]["stats"]
                r_opr = round(st["opr"]["totalPointsNp"] or s_opr, 2)
                raw_dev = st.get("dev", {}).get("totalPoints")
                dev = round(raw_dev, 2) if raw_dev is not None else 10.0
                ties = st.get("ties", 0)
                wr = round((st["wins"] + 0.5 * ties) / st["qualMatchesPlayed"], 3)
                pen = round(max(0.0, st["opr"].get("penaltyPointsCommitted") or 0.0), 2)
            f.write(f'NAME_{i}="{t["name"]}"\nSOPR_{i}="{s_opr}"\nROPR_{i}="{r_opr}"\nAUTO_{i}="{auto}"\nDEV_{i}="{dev}"\nWR_{i}="{wr}"\nPEN_{i}="{pen}"\n')
        exit(0)

    if not team:
        f.write('ERROR="Unfortunately that team number does not exist"\n')
        exit(0)

    f.write(f'TEAM_NUMBER="{team["number"]}"\nTEAM_NAME="{team["name"]}"\nSCHOOL_NAME="{team["schoolName"]}"\n')
    f.write(f'CITY="{team["city"]}"\nSTATE="{team["state"]}"\nCOUNTRY="{team["country"]}"\n')
    f.write(f'ROOKIE_YEAR="{team["rookieYear"]}"\nWEBSITE="{team["website"]}"\nLOGO="{team["avatar"]}"\n')
    if stats:
        f.write(f'TOT_OPR="{round(stats["tot"]["value"], 1)}"\nTOT_RANK="{stats["tot"]["rank"]}"\n')
        f.write(f'AUTO_OPR="{round(stats["auto"]["value"], 1)}"\nDC_OPR="{round(stats["dc"]["value"], 1)}"\nEG_OPR="{round(stats["eg"]["value"], 1)}"\n')
    f.write(f'EVENTS="{", ".join(e["eventCode"] for e in (events or [])) or "None"}"\n')
    f.write(f'AWARDS="{", ".join(a["type"] for a in (awards or [])) or "None"}"\n')
