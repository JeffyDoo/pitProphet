#!/usr/bin/env python3
from concurrent.futures import ThreadPoolExecutor
import json, shlex, sys, urllib.error, urllib.request

API = "https://" + "api.ftcscout.org/rest/v1/teams"
tmp_path = sys.argv[1]
lines = open(tmp_path).read().splitlines()
cmd, nums = lines[0], lines[1].split()

def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "pitProphet"})
    try:
        return json.loads(urllib.request.urlopen(req, timeout=5).read()), ""
    except urllib.error.HTTPError as e:
        if e.code == 429:
            return None, "Rate limit exceeded: please request slower in the future"
        if e.code == 404:
            return None, "not_found"
        if e.code >= 500:
            return None, "FTCScout API temporarily unavailable"
        return None, f"HTTP error {e.code}"
    except (urllib.error.URLError, TimeoutError):
        return None, "Network offline or unreachable"

with ThreadPoolExecutor() as pool:
    if cmd == "predict":
        urls = [u for n in nums for u in (f"{API}/{n}", f"{API}/{n}/quick-stats?season=2026", f"{API}/{n}/events/2026")]
        raw = list(pool.map(fetch, urls))
    else:
        base = f"{API}/{nums[0]}"
        (team, t_err), (stats, _), (events, _), (awards, _) = pool.map(
            fetch, [base, f"{base}/quick-stats?season=2026", f"{base}/events/2026", f"{base}/awards?season=2026"]
        )

def write_err(msg):
    with open(tmp_path, "w") as f:
        f.write(f"ERROR={shlex.quote(msg)}\n")
    exit(0)

if cmd == "predict":
    out = []
    for i, n in enumerate(nums):
        (t, t_err), (s, s_err), (ev, ev_err) = raw[i*3 : i*3+3]
        if not t:
            msg = f"Team {n} not found" if t_err == "not_found" else (t_err or f"Team {n} not found")
            write_err(msg)
        for sub_err in (s_err, ev_err):
            if sub_err and sub_err != "not_found":
                write_err(sub_err)

        tot = (s or {}).get("tot") or {}
        auto = (s or {}).get("auto") or {}
        s_opr = round(tot.get("value") or 0, 2)
        auto_val = round(auto.get("value") or 0, 2)
        r_opr, dev, wr, pen = s_opr, 10.0, 0.5, 0.0

        played = [e for e in (ev or []) if e.get("stats") and e["stats"].get("qualMatchesPlayed", 0) >= 3]
        played.sort(key=lambda e: (e.get("start") or e.get("end") or "", e.get("updatedAt") or ""))
        if played:
            st = played[-1]["stats"]
            opr_blk = st.get("opr") or {}
            r_opr = round(opr_blk.get("totalPointsNp") or s_opr, 2)
            raw_dev = (st.get("dev") or {}).get("totalPoints")
            dev = round(raw_dev, 2) if raw_dev is not None else 10.0
            ties = st.get("ties", 0)
            wr = round((st.get("wins", 0) + 0.5 * ties) / st["qualMatchesPlayed"], 3)
            pen = round(max(0.0, opr_blk.get("penaltyPointsCommitted") or 0.0), 2)

        out.append(f"NAME_{i}={shlex.quote(str(t['name']))}")
        out.append(f"SOPR_{i}={s_opr}\nROPR_{i}={r_opr}\nAUTO_{i}={auto_val}\nDEV_{i}={dev}\nWR_{i}={wr}\nPEN_{i}={pen}")

    with open(tmp_path, "w") as f:
        f.write("\n".join(out) + "\n")
    exit(0)

if not team:
    msg = "Unfortunately that team number does not exist" if t_err == "not_found" else (t_err or "Unfortunately that team number does not exist")
    write_err(msg)

if cmd == "test":
    print(json.dumps({"team": team, "stats": stats, "events": events, "awards": awards}, indent=2))
    exit(0)

with open(tmp_path, "w") as f:
    f.write(f"TEAM_NUMBER={shlex.quote(str(team['number']))}\n")
    f.write(f"TEAM_NAME={shlex.quote(str(team.get('name') or 'N/A'))}\n")
    f.write(f"SCHOOL_NAME={shlex.quote(str(team.get('schoolName') or 'N/A'))}\n")
    f.write(f"CITY={shlex.quote(str(team.get('city') or 'N/A'))}\n")
    f.write(f"STATE={shlex.quote(str(team.get('state') or 'N/A'))}\n")
    f.write(f"COUNTRY={shlex.quote(str(team.get('country') or 'N/A'))}\n")
    f.write(f"ROOKIE_YEAR={shlex.quote(str(team.get('rookieYear') or 'N/A'))}\n")
    f.write(f"WEBSITE={shlex.quote(str(team.get('website') or 'N/A'))}\n")
    f.write(f"LOGO={shlex.quote(str(team.get('avatar') or 'N/A'))}\n")

    tot = (stats or {}).get("tot") or {}
    auto = (stats or {}).get("auto") or {}
    dc = (stats or {}).get("dc") or {}
    eg = (stats or {}).get("eg") or {}
    if tot.get("value") is not None:
        f.write(f"TOT_OPR={round(tot['value'], 1)}\n")
        f.write(f"TOT_RANK={tot.get('rank', 'N/A')}\n")
        f.write(f"AUTO_OPR={round(auto.get('value') or 0, 1)}\n")
        f.write(f"DC_OPR={round(dc.get('value') or 0, 1)}\n")
        f.write(f"EG_OPR={round(eg.get('value') or 0, 1)}\n")

    ev_str = ", ".join(e["eventCode"] for e in (events or []) if e.get("eventCode")) or "None"
    aw_str = ", ".join(a["type"] for a in (awards or []) if a.get("type")) or "None"
    f.write(f"EVENTS={shlex.quote(ev_str)}\n")
    f.write(f"AWARDS={shlex.quote(aw_str)}\n")
