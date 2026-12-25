# PitProphet

A command-line FTC scouting and match-prediction tool built in Bash and Python for the [Hack Club](https://hackclub.com) program [Bashed](https://hackclub.com).

### Features
* Fetches live team profiles, 2026 season OPR quick-stats, event records, and awards concurrently from four [FTCScout](https://ftcscout.org) API endpoints.
* Inspects individual fields (name, school, location, OPR, record, high score, events, awards) or prints a full team scouting card.
* Predicts 2v2 match scores, point differentials, and win probabilities using blended OPR, win-rate momentum, and opponent penalty rates.

---

### Installation and Setup
Clone the repository and run the installer script:

```bash
git clone https://github.com
cd pitProphet
chmod +x pitProphetInstaller.sh
./pitProphetInstaller.sh
```

---

### Usage & Flags

| Command | Example | Description / Sample Output |
| :--- | :--- | :--- |
| `pitProphet <team>` | `pitProphet 19810` | Prints a one-line summary (`Team 19810, Falcons from ...`) |
| `--name <team>` | `pitProphet --name 19810` | `Falcons` |
| `--number <team>` | `pitProphet --number 19810` | `19810` |
| `--school <team>` | `pitProphet --school 19810` | Prints the team's affiliated school or organization |
| `--sponsors <team>` | `pitProphet --sponsors 19810` | Prints the team's listed sponsors |
| `--city <team>` | `pitProphet --city 19810` | Prints the team's city |
| `--state <team>` | `pitProphet --state 19810` | Prints the full state or province name |
| `--country <team>` | `pitProphet --country 19810` | Prints the team's country |
| `--rookie <team>` | `pitProphet --rookie 19810` | Prints the team's rookie year |
| `--website <team>` | `pitProphet --website 19810` | Prints the team's website URL |
| `--logo <team>` | `pitProphet --logo 19810` | Prints the team's avatar/logo URL |
| `--opr <team>` | `pitProphet --opr 19810` | `Total: 142.3 (Rank #12/4500) \| Auto: 45.1 (#18) \| TeleOp: 76.2 (#10) \| Endgame: 21.0 (#25)` |
| `--record <team>` | `pitProphet --record 19810` | `Record: 10-2-0 (12 matches) \| Ranks: USNVSNM1:#1, USNVSNM2:#2` |
| `--high <team>` | `pitProphet --high 19810` | `High Score: 248 pts (Non-Penalty: 238 pts)` |
| `--events <team>` | `pitProphet --events 19810` | `USNVSNM1, USNVSNM2` |
| `--awards <team>` | `pitProphet --awards 19810` | `Inspire (1), Winning Alliance Captain (1)` |
| `--card <team>` | `pitProphet --card 19810` | Prints the full multi-line team scouting card |
| `--predict <r1> <r2> vs <b1> <b2>` | `pitProphet --predict 19810 19810 vs 19810 19810` | `Predicted Winner: Tie (0.0 pts \| 50% confidence)` |
| `--test <team>` | `pitProphet --test 19810` | Dumps the raw JSON responses from all four API endpoints |
| `--help` | `pitProphet --help` | Displays all available flags and usage syntax |

---

### Requirements
* `bash` (4.0+ for associative arrays)
* `python3` (standard library only—no external `pip` packages required)

---

### Notice
* Multiple lookups or match predictions in quick succession may trigger an FTCScout API rate limit (`HTTP 429`), which clears after 30–60 seconds.
