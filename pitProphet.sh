#!/usr/bin/env bash

API="https://api.ftcscout.org/rest/v1/teams"

declare -A STATES=(
	[AL]="Alabama" [AK]="Alaska" [AZ]="Arizona" [AR]="Arkansas" [CA]="California"
	[CO]="Colorado" [CT]="Connecticut" [DE]="Delaware" [FL]="Florida" [GA]="Georgia"
	[HI]="Hawaii" [ID]="Idaho" [IL]="Illinois" [IN]="Indiana" [IA]="Iowa"
	[KS]="Kansas" [KY]="Kentucky" [LA]="Louisiana" [ME]="Maine" [MD]="Maryland"
	[MA]="Massachusetts" [MI]="Michigan" [MN]="Minnesota" [MS]="Mississippi" [MO]="Missouri"
	[MT]="Montana" [NE]="Nebraska" [NV]="Nevada" [NH]="New Hampshire" [NJ]="New Jersey"
	[NM]="New Mexico" [NY]="New York" [NC]="North Carolina" [ND]="North Dakota" [OH]="Ohio"
	[OK]="Oklahoma" [OR]="Oregon" [PA]="Pennsylvania" [RI]="Rhode Island" [SC]="South Carolina"
	[SD]="South Dakota" [TN]="Tennessee" [TX]="Texas" [UT]="Utah" [VT]="Vermont"
	[VA]="Virginia" [WA]="Washington" [WV]="West Virginia" [WI]="Wisconsin" [WY]="Wyoming"
	[DC]="District of Columbia"
)

addPropaganda() {
	local target="${1:-$NOTES_PATH}"
	[[ -z "$target" ]] && return 0
	if ! grep -q "^19810:" "$target" 2>/dev/null; then
		printf "19810: The greatest FTC team on earth\n" >> "$target"
	fi
}

grab_note() {
	local team_num="$1"
	local name="pitProphet-notes.txt"
	local result

	result=$(locate -e -i -b "\\$name" 2>/dev/null | sed -n 1p)
	[[ -z "$result" && -f "$HOME/$name" ]] && result="$HOME/$name"
	[[ -z "$result" || ! -f "$result" ]] && return 0

	grep "^${team_num}:" "$result" 2>/dev/null | sed "s/^${team_num}:[[:space:]]*//"
}

find_file() {
	local name="pitProphet-notes.txt"
	local result
	result=$(locate -e -i -b "\\$name" 2>/dev/null | sed -n 1p)
	[[ -z "$result" && -f "$HOME/$name" ]] && result="$HOME/$name"

	if [[ -z "$result" ]]; then
		read -rp "Could not find $name. Update database? (y/n) " varUpdatedb
		if [[ "${varUpdatedb,,}" == "y" ]]; then
			sudo updatedb
			result=$(locate -e -i -b "\\$name" 2>/dev/null | sed -n 1p)
		fi
	fi

	if [[ -z "$result" ]]; then
		read -rp "Would you like to create $name in $HOME? (y/n) " makeFile
		if [[ "${makeFile,,}" == "y" ]]; then
			result="$HOME/$name"
			touch "$result"
			addPropaganda "$result"
			sudo updatedb
		else
			printf "--note cannot function without %s\n" "$name"
			exit 1
		fi
	fi

	NOTES_PATH="$result"
}

SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
TMP="$(mktemp /tmp/pitprophet.XXXXXX)"
trap 'rm -f "$TMP"' EXIT
call="${0,,}"

# 1. Parse CLI flag, target team number(s), and optional season
if [[ "$1" == --* ]]; then
	cmd="${1/--/}"
	if [[ "$cmd" == "predict" ]]; then
		reference="$2 $3 $4 $5 $6"
		season="${7:-2026}"
	elif [[ "$cmd" == "compare" || "$cmd" == "pick" ]]; then
		reference="$2 $3"
		season="${4:-2026}"
	elif [[ "$cmd" == "search" ]]; then
		reference="${*:2}"
	else
		reference="${2:-}"
		season="${3:-2026}"
		if [[ -z "$reference" && "$cmd" != "help" && "$cmd" != "falcons" ]]; then
			reference="19810"
		fi
	fi
else
	cmd=""
	reference="$1"
	season="${2:-2026}"
fi

# 2. Handle standalone commands
if [[ "$cmd" == "falcons" ]]; then
	sleep 0.5
	printf "The best ftc team on earth\n"
	exit 0
fi

if [[ "$cmd" == "note" ]]; then
	team_num="$2"
	note_text="${*:3}"

	if [[ ! "$team_num" =~ ^[0-9]+$ ]]; then
		printf "Usage: pitProphet --note <team_number> [your note]\n"
		exit 1
	fi

	find_file

	if [[ -z "$note_text" ]]; then
		existing=$(grep "^${team_num}:" "$NOTES_PATH" 2>/dev/null | cut -d':' -f2-)
		if [[ -n "$existing" ]]; then
			printf "Note for %s:%s\n" "$team_num" "$existing"
		else
			printf "No note saved for %s.\n" "$team_num"
		fi
	elif [[ "${note_text,,}" == "clear" ]]; then
		kept_notes=$(grep -v "^${team_num}:" "$NOTES_PATH" 2>/dev/null)
		printf "%s\n" "$kept_notes" > "$NOTES_PATH"
		printf "Cleared note for %s.\n" "$team_num"
	else
		kept_notes=$(grep -v "^${team_num}:" "$NOTES_PATH" 2>/dev/null)
		{ [[ -n "$kept_notes" ]] && printf "%s\n" "$kept_notes"; printf "%s: %s\n" "$team_num" "$note_text"; } > "$NOTES_PATH"
		printf "Saved note for %s: %s\n" "$team_num" "$note_text"
	fi
	exit 0
fi

if [[ -z "$reference" || "$cmd" == "help" ]]; then
	printf "Usage: pitProphet [--name|--number|--school|--sponsors|--city|--state|--country|--rookie|--website|--logo|--opr|--record|--high|--location|--winrate|--card|--events|--awards|--search|--compare|--pick|--predict|--note|--test] <team_number_or_name> [season eg. 2026]\n"
	exit 0
fi

# 3. Validate input, build API URLs, and fetch flattened JSON arrays via Python
if [[ "$call" == *"pitprophet"* ]]; then

	if [[ "$cmd" == "predict" ]]; then
		reference="${reference/ vs / }"
		read -r R1 R2 B1 B2 <<< "$reference"
		if [[ ! "$R1 $R2 $B1 $B2" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]]; then
			printf "Usage: pitProphet --predict <red1> <red2> vs <blue1> <blue2>\n"
			exit 1
		fi

		printf "predict\n" > "$TMP"
		for team_num in "$R1" "$R2" "$B1" "$B2"; do
			printf "%s/%s\n" "$API" "$team_num" >> "$TMP"
			printf "%s/%s/quick-stats?season=%s\n" "$API" "$team_num" "$season" >> "$TMP"
			printf "%s/%s/events/%s\n" "$API" "$team_num" "$season" >> "$TMP"
		done
	elif [[ "$cmd" == "compare" || "$cmd" == "pick" ]]; then
		read -r T1 T2 <<< "$reference"
		if [[ ! "$T1 $T2" =~ ^[0-9]+\ [0-9]+$ ]]; then
			printf "Usage: pitProphet --%s <team1> <team2> [season]\n" "$cmd"
			exit 1
		fi

		printf "%s\n" "$cmd" > "$TMP"
		for team_num in "$T1" "$T2"; do
			printf "%s/%s\n" "$API" "$team_num" >> "$TMP"
			printf "%s/%s/quick-stats?season=%s\n" "$API" "$team_num" "$season" >> "$TMP"
			printf "%s/%s/events/%s\n" "$API" "$team_num" "$season" >> "$TMP"
		done
	elif [[ "$cmd" == "search" ]]; then
		searchName="${reference// /%20}"
		printf "search\n" > "$TMP"
		printf "%s/search?searchText=%s\n" "$API" "$searchName" >> "$TMP"
	else
		if [[ ! "$reference" =~ ^[0-9]+$ ]]; then
			printf "Please use a valid team number\n"
			exit 1
		fi

		printf "%s\n" "${cmd:-single}" > "$TMP"
		printf "%s/%s\n" "$API" "$reference" >> "$TMP"
		printf "%s/%s/quick-stats?season=%s\n" "$API" "$reference" "$season" >> "$TMP"
		printf "%s/%s/events/%s\n" "$API" "$reference" "$season" >> "$TMP"
		printf "%s/%s/awards?season=%s\n" "$API" "$reference" "$season" >> "$TMP"
	fi

	"$SCRIPT_DIR/pythonHelper.py" "$TMP"

	if [[ "$cmd" == "test" ]]; then
		exit 0
	fi

	source "$TMP"

	# 4a. Search mode: show top 20 results in aligned columns
	if [[ "$cmd" == "search" ]]; then
		if [[ -n "${R_ERR[0]}" ]]; then
			printf "%s\n" "${R_ERR[0]}"
			exit 1
		fi

		total_found="${R_LEN[0]:-0}"
		if (( total_found == 0 )); then
			printf "No teams found matching '%s'.\n" "$reference"
			exit 0
		fi

		limit=$total_found
		(( limit > 20 )) && limit=20

		# Compute max column widths across the top results
		w_num=4
		w_name=4
		i=0
		while [[ $i -lt $limit ]]; do
			num="${R_ITEM_number[$i]}"
			name="${R_ITEM_name[$i]}"
			(( ${#num} > w_num )) && w_num=${#num}
			(( ${#name} > w_name )) && w_name=${#name}
			i=$((i + 1))
		done

		printf "=== Search: '%s' (Showing %d of %d) ===\n" "$reference" "$limit" "$total_found"
		i=0
		while [[ $i -lt $limit ]]; do
			num="${R_ITEM_number[$i]}"
			name="${R_ITEM_name[$i]}"
			city="${R_ITEM_city[$i]:-Unknown}"
			st="${R_ITEM_state[$i]:-}"
			country="${R_ITEM_country[$i]:-}"
			loc="$city${st:+, $st}${country:+ ($country)}"

			printf "%2d) %-*s | %-*s | %s\n" \
				"$((i + 1))" "$w_num" "$num" "$w_name" "$name" "$loc"
			i=$((i + 1))
		done
		printf "\n"
		exit 0
	fi

	# 4. Predict mode: validate responses, find latest event, blend OPRs in Bash
	if [[ "$cmd" == "predict" ]]; then
		ALL_TEAMS=("$R1" "$R2" "$B1" "$B2")
		i=0
		while [[ $i -lt 4 ]]; do
			team_idx=$((i * 3))
			stat_idx=$((i * 3 + 1))
			ev_idx=$((i * 3 + 2))

			if [[ -n "${R_ERR[$team_idx]}" ]]; then
				if [[ "${R_ERR[$team_idx]}" == "not_found" ]]; then
					printf "Team %s not found\n" "${ALL_TEAMS[$i]}"
				else
					printf "%s\n" "${R_ERR[$team_idx]}"
				fi
				exit 1
			fi

			if [[ -n "${R_ERR[$stat_idx]}" && "${R_ERR[$stat_idx]}" != "not_found" ]]; then
				printf "%s\n" "${R_ERR[$stat_idx]}"
				exit 1
			fi

			if [[ -n "${R_ERR[$ev_idx]}" && "${R_ERR[$ev_idx]}" != "not_found" ]]; then
				printf "%s\n" "${R_ERR[$ev_idx]}"
				exit 1
			fi

			t_name="${R_name[$team_idx]:-Team ${ALL_TEAMS[$i]}}"
			s_opr="${R_tot_value[$stat_idx]:-0.0}"
			auto_val="${R_auto_value[$stat_idx]:-0.0}"

			r_opr="$s_opr"
			dev="10.0"
			wr="0.5"
			pen="0.0"
			best_stamp=""

			ev_len="${R_LEN[$ev_idx]:-0}"
			j=0
			while [[ $j -lt $ev_len ]]; do
				slot=$((ev_idx * 100 + j))
				matches="${R_ITEM_stats_qualMatchesPlayed[$slot]:-0}"

				if [[ $matches -ge 3 ]]; then
					d_str="${R_ITEM_start[$slot]}"
					if [[ -z "$d_str" ]]; then
						d_str="${R_ITEM_end[$slot]}"
					fi
					stamp="${d_str}_${R_ITEM_updatedAt[$slot]}"

					if [[ -z "$best_stamp" || "$stamp" > "$best_stamp" ]]; then
						best_stamp="$stamp"

						if [[ -n "${R_ITEM_stats_opr_totalPointsNp[$slot]}" ]]; then
							r_opr="${R_ITEM_stats_opr_totalPointsNp[$slot]}"
						fi

						if [[ -n "${R_ITEM_stats_dev_totalPoints[$slot]}" ]]; then
							dev="${R_ITEM_stats_dev_totalPoints[$slot]}"
						fi

						w_val="${R_ITEM_stats_wins[$slot]:-0}"
						t_val="${R_ITEM_stats_ties[$slot]:-0}"
						wr=$(awk "BEGIN {print ($w_val + 0.5 * $t_val) / $matches}")

						p_val="${R_ITEM_stats_opr_penaltyPointsCommitted[$slot]:-0.0}"
						pen=$(awk "BEGIN {if ($p_val > 0) print $p_val; else print 0.0}")
					fi
				fi

				j=$((j + 1))
			done

			base_opr=$(awk "BEGIN {print (0.70 * $r_opr) + (0.30 * $s_opr)}")
			adj_opr=$(awk "BEGIN {a = $base_opr * (1 + 0.06 * ($wr - 0.5)); if (a < 0) a = 0; print a}")

			NAME[$i]="$t_name"
			OPR[$i]="$base_opr"
			ADJ[$i]="$adj_opr"
			AUTO[$i]="$auto_val"
			DEV[$i]="$dev"
			PEN[$i]="$pen"

			i=$((i + 1))
		done

		RED_SCORE=$(awk "BEGIN {printf \"%.1f\", ${ADJ[0]} + ${ADJ[1]} + (0.25 * (${PEN[2]} + ${PEN[3]}))}")
		BLUE_SCORE=$(awk "BEGIN {printf \"%.1f\", ${ADJ[2]} + ${ADJ[3]} + (0.25 * (${PEN[0]} + ${PEN[1]}))}")
		RED_RAW=$(awk "BEGIN {printf \"%.1f\", ${OPR[0]} + ${OPR[1]}}")
		BLUE_RAW=$(awk "BEGIN {printf \"%.1f\", ${OPR[2]} + ${OPR[3]}}")
		RED_AUTO=$(awk "BEGIN {printf \"%.1f\", ${AUTO[0]} + ${AUTO[1]}}")
		BLUE_AUTO=$(awk "BEGIN {printf \"%.1f\", ${AUTO[2]} + ${AUTO[3]}}")

		printf "math\n%s\n%s\n%s\n%s\n%s\n%s\n" "$RED_SCORE" "$BLUE_SCORE" "${DEV[0]}" "${DEV[1]}" "${DEV[2]}" "${DEV[3]}" > "$TMP"
		"$SCRIPT_DIR/pythonHelper.py" "$TMP"
		source "$TMP"

		printf "Red  (%s %s & %s %s): %s pts (Blended OPR: %s | Auto: %s)\n" "$R1" "${NAME[0]}" "$R2" "${NAME[1]}" "$RED_SCORE" "$RED_RAW" "$RED_AUTO"
		printf "Blue (%s %s & %s %s): %s pts (Blended OPR: %s | Auto: %s)\n" "$B1" "${NAME[2]}" "$B2" "${NAME[3]}" "$BLUE_SCORE" "$BLUE_RAW" "$BLUE_AUTO"

		if [[ "$WINNER" == "Red" ]]; then
			printf "Predicted Winner: Red (%s & %s) by +%s pts (~%s%% confidence)\n" "${NAME[0]}" "${NAME[1]}" "$DIFF" "$CONF"
		elif [[ "$WINNER" == "Blue" ]]; then
			printf "Predicted Winner: Blue (%s & %s) by +%s pts (~%s%% confidence)\n" "${NAME[2]}" "${NAME[3]}" "$DIFF" "$CONF"
		else
			printf "Predicted Winner: Tie (0.0 pts | 50%% confidence)\n"
		fi
		exit 0
	fi

	# 4b. Compare / Pick mode: unpack 2 teams, run predict-grade evaluation, and output
	if [[ "$cmd" == "compare" || "$cmd" == "pick" ]]; then
		TWO_TEAMS=("$T1" "$T2")
		i=0
		while [[ $i -lt 2 ]]; do
			team_idx=$((i * 3))
			stat_idx=$((i * 3 + 1))
			ev_idx=$((i * 3 + 2))

			if [[ -n "${R_ERR[$team_idx]}" ]]; then
				if [[ "${R_ERR[$team_idx]}" == "not_found" ]]; then
					printf "Team %s not found\n" "${TWO_TEAMS[$i]}"
				else
					printf "%s\n" "${R_ERR[$team_idx]}"
				fi
				exit 1
			fi

			if [[ -n "${R_ERR[$stat_idx]}" && "${R_ERR[$stat_idx]}" != "not_found" ]]; then
				printf "%s\n" "${R_ERR[$stat_idx]}"
				exit 1
			fi

			if [[ -n "${R_ERR[$ev_idx]}" && "${R_ERR[$ev_idx]}" != "not_found" ]]; then
				printf "%s\n" "${R_ERR[$ev_idx]}"
				exit 1
			fi

			s_opr="${R_tot_value[$stat_idx]:-0.0}"
			C_NAME[$i]="${R_name[$team_idx]:-Team ${TWO_TEAMS[$i]}}"
			C_TOT[$i]=$(awk "BEGIN {printf \"%.1f\", $s_opr}")
			C_AUTO[$i]=$(awk "BEGIN {printf \"%.1f\", ${R_auto_value[$stat_idx]:-0}}")
			C_DC[$i]=$(awk "BEGIN {printf \"%.1f\", ${R_dc_value[$stat_idx]:-0}}")
			C_EG[$i]=$(awk "BEGIN {printf \"%.1f\", ${R_eg_value[$stat_idx]:-0}}")
			C_RANK[$i]="${R_tot_rank[$stat_idx]:-N/A}"

			wins=0
			losses=0
			ties=0
			matches=0
			high=0

			r_opr="$s_opr"
			dev="10.0"
			recent_wr="0.5"
			pen="0.0"
			best_stamp=""

			ev_i=0
			while [[ $ev_i -lt ${R_LEN[$ev_idx]:-0} ]]; do
				slot=$((ev_idx * 100 + ev_i))
				qual_matches="${R_ITEM_stats_qualMatchesPlayed[$slot]:-0}"

				if [[ $qual_matches -gt 0 ]]; then
					w_ev="${R_ITEM_stats_wins[$slot]:-0}"
					l_ev="${R_ITEM_stats_losses[$slot]:-0}"
					t_ev="${R_ITEM_stats_ties[$slot]:-0}"

					wins=$((wins + w_ev))
					losses=$((losses + l_ev))
					ties=$((ties + t_ev))
					matches=$((matches + qual_matches))

					ev_high="${R_ITEM_stats_max_totalPoints[$slot]:-0}"
					if [[ $ev_high -gt $high ]]; then
						high=$ev_high
					fi

					if [[ $qual_matches -ge 3 ]]; then
						d_str="${R_ITEM_start[$slot]}"
						if [[ -z "$d_str" ]]; then
							d_str="${R_ITEM_end[$slot]}"
						fi
						stamp="${d_str}_${R_ITEM_updatedAt[$slot]}"

						if [[ -z "$best_stamp" || "$stamp" > "$best_stamp" ]]; then
							best_stamp="$stamp"

							if [[ -n "${R_ITEM_stats_opr_totalPointsNp[$slot]}" ]]; then
								r_opr="${R_ITEM_stats_opr_totalPointsNp[$slot]}"
							fi

							if [[ -n "${R_ITEM_stats_dev_totalPoints[$slot]}" ]]; then
								dev="${R_ITEM_stats_dev_totalPoints[$slot]}"
							fi

							recent_wr=$(awk "BEGIN {print ($w_ev + 0.5 * $t_ev) / $qual_matches}")

							p_val="${R_ITEM_stats_opr_penaltyPointsCommitted[$slot]:-0.0}"
							pen=$(awk "BEGIN {if ($p_val > 0) print $p_val; else print 0.0}")
						fi
					fi
				fi
				ev_i=$((ev_i + 1))
			done

			C_REC[$i]="$wins-$losses-$ties"
			C_HIGH[$i]="$high"
			if [[ $matches -gt 0 ]]; then
				C_WR[$i]=$(awk "BEGIN {printf \"%.1f\", (($wins + 0.5 * $ties) / $matches) * 100}")
			else
				C_WR[$i]="0.0"
			fi

			base_opr=$(awk "BEGIN {print (0.70 * $r_opr) + (0.30 * $s_opr)}")
			adj_opr=$(awk "BEGIN {a = $base_opr * (1 + 0.06 * ($recent_wr - 0.5)); if (a < 0) a = 0; print a}")
			pick_score=$(awk "BEGIN {s = $adj_opr - (0.15 * $dev) - (0.25 * $pen); if (s < 0) s = 0; printf \"%.1f\", s}")

			C_BLENDED[$i]=$(awk "BEGIN {printf \"%.1f\", $base_opr}")
			C_DEV[$i]=$(awk "BEGIN {printf \"%.1f\", $dev}")
			C_PEN[$i]=$(awk "BEGIN {printf \"%.1f\", $pen}")
			C_SCORE[$i]="$pick_score"

			i=$((i + 1))
		done

		note1=$(grab_note "$T1")
		note2=$(grab_note "$T2")

		if [[ "$cmd" == "compare" ]]; then
			col1_tot="${C_TOT[0]} (#${C_RANK[0]})"
			col2_tot="${C_TOT[1]} (#${C_RANK[1]})"
			col1_rec="${C_REC[0]} (${C_WR[0]}%)"
			col2_rec="${C_REC[1]} (${C_WR[1]}%)"
			col1_hi="${C_HIGH[0]} pts"
			col2_hi="${C_HIGH[1]} pts"

			printf "=== %s (%s) vs %s (%s) [%s] ===\n" "$T1" "${C_NAME[0]}" "$T2" "${C_NAME[1]}" "$season"
			printf "%-13s: %-18s | %s\n" "Total OPR"   "$col1_tot"       "$col2_tot"
			printf "%-13s: %-18s | %s\n" "Blended OPR" "${C_BLENDED[0]}" "${C_BLENDED[1]}"
			printf "%-13s: %-18s | %s\n" "Auto OPR"    "${C_AUTO[0]}"    "${C_AUTO[1]}"
			printf "%-13s: %-18s | %s\n" "TeleOp OPR"  "${C_DC[0]}"      "${C_DC[1]}"
			printf "%-13s: %-18s | %s\n" "Endgame OPR" "${C_EG[0]}"      "${C_EG[1]}"
			printf "%-13s: %-18s | %s\n" "Record"      "$col1_rec"       "$col2_rec"
			printf "%-13s: %-18s | %s\n" "High Score"  "$col1_hi"        "$col2_hi"
			if [[ -n "$note1" || -n "$note2" ]]; then
				printf "%-13s: %-18s | %s\n" "Note" "${note1:-None}" "${note2:-None}"
			fi
		else
			s1=""; s2=""; w1=""; w2=""

			# Head-to-head category edges
			if awk "BEGIN {exit !(${C_AUTO[0]} > ${C_AUTO[1]})}"; then
				s1="$s1 Auto"; w2="$w2 Auto"
			elif awk "BEGIN {exit !(${C_AUTO[1]} > ${C_AUTO[0]})}"; then
				s2="$s2 Auto"; w1="$w1 Auto"
			fi

			if awk "BEGIN {exit !(${C_DC[0]} > ${C_DC[1]})}"; then
				s1="$s1 TeleOp"; w2="$w2 TeleOp"
			elif awk "BEGIN {exit !(${C_DC[1]} > ${C_DC[0]})}"; then
				s2="$s2 TeleOp"; w1="$w1 TeleOp"
			fi

			if awk "BEGIN {exit !(${C_EG[0]} > ${C_EG[1]})}"; then
				s1="$s1 Endgame"; w2="$w2 Endgame"
			elif awk "BEGIN {exit !(${C_EG[1]} > ${C_EG[0]})}"; then
				s2="$s2 Endgame"; w1="$w1 Endgame"
			fi

			if awk "BEGIN {exit !(${C_WR[0]} > ${C_WR[1]})}"; then
				s1="$s1 WinRate"; w2="$w2 WinRate"
			elif awk "BEGIN {exit !(${C_WR[1]} > ${C_WR[0]})}"; then
				s2="$s2 WinRate"; w1="$w1 WinRate"
			fi

			# Head-to-head relative consistency (StdDev / Blended OPR)
			if [[ "${C_REC[0]}" != "0-0-0" && "${C_REC[1]}" != "0-0-0" ]]; then
				rel0=$(awk "BEGIN {print (${C_BLENDED[0]} > 0) ? (${C_DEV[0]} / ${C_BLENDED[0]}) : 999}")
				rel1=$(awk "BEGIN {print (${C_BLENDED[1]} > 0) ? (${C_DEV[1]} / ${C_BLENDED[1]}) : 999}")
				if awk "BEGIN {exit !($rel0 < $rel1)}"; then
					s1="$s1 Consistency"; w2="$w2 Volatility"
				elif awk "BEGIN {exit !($rel1 < $rel0)}"; then
					s2="$s2 Consistency"; w1="$w1 Volatility"
				fi
			fi

			# Objective team-specific watchouts
			if [[ "${C_REC[0]}" == "0-0-0" ]]; then
				w1="$w1 NoMatches"
			else
				if awk "BEGIN {exit !(${C_DEV[0]} > 12.0 && ${C_BLENDED[0]} > 0 && (${C_DEV[0]} / ${C_BLENDED[0]}) > 0.35)}"; then
					w1="$w1 Streaky(±${C_DEV[0]})"
				fi
				if awk "BEGIN {exit !(${C_PEN[0]} > 5.0)}"; then
					w1="$w1 FoulProne(${C_PEN[0]}/m)"
				fi
			fi

			if [[ "${C_REC[1]}" == "0-0-0" ]]; then
				w2="$w2 NoMatches"
			else
				if awk "BEGIN {exit !(${C_DEV[1]} > 12.0 && ${C_BLENDED[1]} > 0 && (${C_DEV[1]} / ${C_BLENDED[1]}) > 0.35)}"; then
					w2="$w2 Streaky(±${C_DEV[1]})"
				fi
				if awk "BEGIN {exit !(${C_PEN[1]} > 5.0)}"; then
					w2="$w2 FoulProne(${C_PEN[1]}/m)"
				fi
			fi

			printf "math\n%s\n%s\n%s\n0.0\n%s\n0.0\n" "${C_SCORE[0]}" "${C_SCORE[1]}" "${C_DEV[0]}" "${C_DEV[1]}" > "$TMP"
			"$SCRIPT_DIR/pythonHelper.py" "$TMP"
			source "$TMP"

			label1="$T1 (${C_NAME[0]})"
			label2="$T2 (${C_NAME[1]})"
			w=${#label1}
			[[ ${#label2} -gt $w ]] && w=${#label2}

			printf "=== Alliance Pick: %s vs %s [%s] ===\n" "$label1" "$label2" "$season"
			printf "%-*s | Rating: %-5s (Blended: %s | StdDev: ±%s | Fouls: %s)\n" "$w" "$label1" "${C_SCORE[0]}" "${C_BLENDED[0]}" "${C_DEV[0]}" "${C_PEN[0]}"
			printf "%-*s | Rating: %-5s (Blended: %s | StdDev: ±%s | Fouls: %s)\n" "$w" "$label2" "${C_SCORE[1]}" "${C_BLENDED[1]}" "${C_DEV[1]}" "${C_PEN[1]}"
			printf "%s\n" "---------------------------------------------------------------------------"
			printf "%-*s | Strengths:%s\n" "$w" "$label1" "${s1:- None}"
			printf "%-*s | Watchouts:%s\n" "$w" "$label1" "${w1:- None}"
			[[ -n "$note1" ]] && printf "%-*s | Note: %s\n" "$w" "$label1" "$note1"
			printf "%-*s | Strengths:%s\n" "$w" "$label2" "${s2:- None}"
			printf "%-*s | Watchouts:%s\n" "$w" "$label2" "${w2:- None}"
			[[ -n "$note2" ]] && printf "%-*s | Note: %s\n" "$w" "$label2" "$note2"
			printf "%s\n" "---------------------------------------------------------------------------"

			if [[ "$WINNER" == "Red" ]]; then
				printf "Recommended Pick: %s (+%s rating | ~%s%% win edge)\n" "$label1" "$DIFF" "$CONF"
			elif [[ "$WINNER" == "Blue" ]]; then
				printf "Recommended Pick: %s (+%s rating | ~%s%% win edge)\n" "$label2" "$DIFF" "$CONF"
			else
				printf "Recommended Pick: Even Matchup (0.0 diff | 50%% edge)\n"
			fi
		fi
		exit 0
	fi

	# 5. Single-team mode: check errors and map array fields
	if [[ -n "${R_ERR[0]}" ]]; then
		if [[ "${R_ERR[0]}" == "not_found" ]]; then
			printf "Unfortunately that team number does not exist\n"
		else
			printf "%s\n" "${R_ERR[0]}"
		fi
		exit 1
	fi

	TEAM_NUMBER="${R_number[0]:-N/A}"
	TEAM_NAME="${R_name[0]:-N/A}"
	SCHOOL_NAME="${R_schoolName[0]:-N/A}"
	CITY="${R_city[0]:-N/A}"
	STATE="${R_state[0]:-N/A}"
	COUNTRY="${R_country[0]:-N/A}"
	ROOKIE_YEAR="${R_rookieYear[0]:-N/A}"
	WEBSITE="${R_website[0]:-N/A}"
	LOGO="${R_avatar[0]:-N/A}"

	if [[ "$STATE" != "N/A" && -n "${STATES[$STATE]}" ]]; then
		STATE="${STATES[$STATE]}"
	fi

	SPONSORS=""
	s_idx=0
	while [[ $s_idx -lt ${R_sponsors_LEN[0]:-0} ]]; do
		if [[ -n "${R_sponsors_ITEM[$s_idx]}" ]]; then
			if [[ -z "$SPONSORS" ]]; then
				SPONSORS="${R_sponsors_ITEM[$s_idx]}"
			else
				SPONSORS="$SPONSORS, ${R_sponsors_ITEM[$s_idx]}"
			fi
		fi
		s_idx=$((s_idx + 1))
	done
	SPONSORS="${SPONSORS:-None}"

	TEAM_COUNT="${R_count[1]:-N/A}"
	TOT_OPR="N/A"
	AUTO_OPR="N/A"
	DC_OPR="N/A"
	EG_OPR="N/A"

	if [[ -n "${R_tot_value[1]}" ]]; then
		TOT_OPR=$(awk "BEGIN {printf \"%.1f\", ${R_tot_value[1]}}")
		AUTO_OPR=$(awk "BEGIN {printf \"%.1f\", ${R_auto_value[1]:-0}}")
		DC_OPR=$(awk "BEGIN {printf \"%.1f\", ${R_dc_value[1]:-0}}")
		EG_OPR=$(awk "BEGIN {printf \"%.1f\", ${R_eg_value[1]:-0}}")
	fi

	TOT_RANK="${R_tot_rank[1]:-N/A}"
	AUTO_RANK="${R_auto_rank[1]:-N/A}"
	DC_RANK="${R_dc_rank[1]:-N/A}"
	EG_RANK="${R_eg_rank[1]:-N/A}"

	# 6. Aggregate event stats, high scores, and rank lists in Bash (Response 2 -> base slot 200)
	WINS=0
	LOSSES=0
	TIES=0
	MATCHES_PLAYED=0
	HIGH_SCORE=0
	HIGH_SCORE_NP=0
	EVENTS=""
	EVENT_RANKS=""

	i=0
	while [[ $i -lt ${R_LEN[2]:-0} ]]; do
		slot=$((200 + i))
		code="${R_ITEM_eventCode[$slot]}"

		if [[ -n "$code" ]]; then
			if [[ -z "$EVENTS" ]]; then
				EVENTS="$code"
			else
				EVENTS="$EVENTS, $code"
			fi
		fi

		if [[ -n "${R_ITEM_stats_qualMatchesPlayed[$slot]}" ]]; then
			WINS=$((WINS + ${R_ITEM_stats_wins[$slot]:-0}))
			LOSSES=$((LOSSES + ${R_ITEM_stats_losses[$slot]:-0}))
			TIES=$((TIES + ${R_ITEM_stats_ties[$slot]:-0}))
			MATCHES_PLAYED=$((MATCHES_PLAYED + ${R_ITEM_stats_qualMatchesPlayed[$slot]:-0}))

			ev_rank="${R_ITEM_stats_rank[$slot]}"
			if [[ -n "$code" && -n "$ev_rank" ]]; then
				entry="$code:#$ev_rank"
				if [[ -z "$EVENT_RANKS" ]]; then
					EVENT_RANKS="$entry"
				else
					EVENT_RANKS="$EVENT_RANKS, $entry"
				fi
			fi

			ev_high="${R_ITEM_stats_max_totalPoints[$slot]:-0}"
			if [[ $ev_high -gt $HIGH_SCORE ]]; then
				HIGH_SCORE=$ev_high
			fi

			ev_high_np="${R_ITEM_stats_max_totalPointsNp[$slot]:-0}"
			if [[ $ev_high_np -gt $HIGH_SCORE_NP ]]; then
				HIGH_SCORE_NP=$ev_high_np
			fi
		fi

		i=$((i + 1))
	done

	RECORD="$WINS-$LOSSES-$TIES"
	EVENTS="${EVENTS:-None}"
	EVENT_RANKS="${EVENT_RANKS:-None}"

	# 7. Assemble awards list in Bash (Response 3 -> base slot 300)
	AWARDS=""
	j=0
	while [[ $j -lt ${R_LEN[3]:-0} ]]; do
		slot=$((300 + j))
		aw_type="${R_ITEM_type[$slot]}"
		aw_place="${R_ITEM_placement[$slot]:-?}"

		if [[ -n "$aw_type" ]]; then
			entry="$aw_type ($aw_place)"
			if [[ -z "$AWARDS" ]]; then
				AWARDS="$entry"
			else
				AWARDS="$AWARDS, $entry"
			fi
		fi

		j=$((j + 1))
	done
	AWARDS="${AWARDS:-None}"

	# 8. Print requested single-team output
	if [[ "$cmd" == "name" ]]; then
		printf "%s\n" "$TEAM_NAME"
	elif [[ "$cmd" == "number" ]]; then
		printf "%s\n" "$TEAM_NUMBER"
	elif [[ "$cmd" == "school" ]]; then
		printf "%s\n" "$SCHOOL_NAME"
	elif [[ "$cmd" == "sponsors" ]]; then
		printf "%s\n" "$SPONSORS"
	elif [[ "$cmd" == "city" ]]; then
		printf "%s\n" "$CITY"
	elif [[ "$cmd" == "state" ]]; then
		printf "%s\n" "$STATE"
	elif [[ "$cmd" == "country" ]]; then
		printf "%s\n" "$COUNTRY"
	elif [[ "$cmd" == "rookie" || "$cmd" == "rookie year" || "$cmd" == "rookieyear" ]]; then
		printf "%s\n" "$ROOKIE_YEAR"
	elif [[ "$cmd" == "website" ]]; then
		printf "%s\n" "$WEBSITE"
	elif [[ "$cmd" == "logo" ]]; then
		printf "%s\n" "$LOGO"
	elif [[ "$cmd" == "opr" ]]; then
		printf "Total: %s (Rank #%s/%s) | Auto: %s (#%s) | TeleOp: %s (#%s) | Endgame: %s (#%s)\n" \
			"$TOT_OPR" "$TOT_RANK" "$TEAM_COUNT" \
			"$AUTO_OPR" "$AUTO_RANK" \
			"$DC_OPR" "$DC_RANK" \
			"$EG_OPR" "$EG_RANK"
	elif [[ "$cmd" == "record" ]]; then
		printf "Record: %s (%s matches) | Ranks: %s\n" "$RECORD" "$MATCHES_PLAYED" "$EVENT_RANKS"
	elif [[ "$cmd" == "high" ]]; then
		printf "High Score: %s pts (Non-Penalty: %s pts)\n" "$HIGH_SCORE" "$HIGH_SCORE_NP"
	elif [[ "$cmd" == "events" ]]; then
		printf "%s\n" "$EVENTS"
	elif [[ "$cmd" == "awards" ]]; then
		printf "%s\n" "$AWARDS"
	elif [[ "$cmd" == "card" ]]; then
		printf "=== Team %s: %s ===\n" "$TEAM_NUMBER" "$TEAM_NAME"
		printf "Location : %s, %s (%s) | Rookie: %s\n" "$CITY" "$STATE" "$COUNTRY" "$ROOKIE_YEAR"
		printf "School   : %s\n" "$SCHOOL_NAME"
		printf "Record   : %s (%s matches) | High: %s pts\n" "$RECORD" "$MATCHES_PLAYED" "$HIGH_SCORE"
		printf "OPR      : %s (#%s) | Auto: %s | TeleOp: %s | Endgame: %s\n" "$TOT_OPR" "$TOT_RANK" "$AUTO_OPR" "$DC_OPR" "$EG_OPR"
		printf "Events   : %s (%s)\n" "$EVENTS" "$EVENT_RANKS"
		printf "Awards   : %s\n" "$AWARDS"
		team_note=$(grab_note "$TEAM_NUMBER")
		[[ -n "$team_note" ]] && printf "Note     : %s\n" "$team_note"
	elif [[ "$cmd" == "winrate" ]]; then
		if [[ $MATCHES_PLAYED -gt 0 ]]; then
			winrate=$(awk "BEGIN {printf \"%.1f%%\", (($WINS + 0.5 * $TIES) / $MATCHES_PLAYED) * 100}")
			printf "Winrate: %s (%s)\n" "$winrate" "$RECORD"
		else
			printf "Winrate: N/A (0 matches played)\n"
		fi
	elif [[ "$cmd" == "location" ]]; then
		printf "%s, %s, %s\n" "$CITY" "$STATE" "$COUNTRY"
	else
		printf "Team %s, %s from %s %s %s %s\n" \
			"$TEAM_NUMBER" "$TEAM_NAME" "$SCHOOL_NAME" \
			"$CITY" "$STATE" "$COUNTRY"
	fi
fi
