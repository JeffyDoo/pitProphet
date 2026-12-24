#!/usr/bin/env bash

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

SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
TMP="$(mktemp /tmp/pitprophet.XXXXXX)"
trap 'rm -f "$TMP"' EXIT
call="${0,,}"

if [[ "$1" == --* ]]; then
	cmd="${1/--/}"
	reference="${*:2}"
	[[ -z "$reference" && "$cmd" != "help" && "$cmd" != "predict" && "$cmd" != "falcons" ]] && reference="19810"
else
	cmd=""
	reference="$1"
fi

if [[ "$cmd" == "falcons" ]]; then
	sleep 0.5
	printf "The best ftc team on earth\n"
	exit 0
fi

if [[ -z "$reference" || "$cmd" == "help" ]]; then
	printf "Usage: pitProphet [--name|--number|--school|--city|--state|--country|--rookie|--website|--logo|--opr|--events|--awards|--predict|--test] <team_number eg. 19810>\n"
	exit 0
fi

if [[ "$call" == *"pitprophet"* ]]; then

	if [[ "$cmd" == "predict" ]]; then
		reference="${reference/ vs / }"
		read -r R1 R2 B1 B2 <<< "$reference"
		if [[ ! "$R1 $R2 $B1 $B2" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]]; then
			printf "Usage: pitProphet --predict <red1> <red2> vs <blue1> <blue2>\n"
			exit 1
		fi
		reference="$R1 $R2 $B1 $B2"
	elif [[ ! "$reference" =~ ^[0-9]+$ ]]; then
		printf "Please use a valid team number\n"
		exit 1
	fi

	printf "%s\n%s\n" "$cmd" "$reference" > "$TMP"
	"$SCRIPT_DIR/pythonHelper.py" "$TMP"
	if [[ "$cmd" == "test" ]]; then
		exit 0
	fi
	source "$TMP"

	if [[ -n "$STATE" && -n "${STATES[$STATE]}" ]]; then
		STATE="${STATES[$STATE]}"
	fi

	if [[ -n "$ERROR" ]]; then
		printf "%s\n" "$ERROR"
		exit 1
	elif [[ "$cmd" == "predict" ]]; then
		for i in 0 1 2 3; do
			sopr="SOPR_$i"; ropr="ROPR_$i"; wr="WR_$i"
			base_opr=$(awk "BEGIN {print (0.70 * ${!ropr}) + (0.30 * ${!sopr})}")
			adj=$(awk "BEGIN {
				a = $base_opr * (1 + 0.06 * (${!wr} - 0.5));
				if (a < 0) a = 0;
				print a
			}")
			eval "OPR_$i=$base_opr"
			eval "ADJ_$i=$adj"
		done

		RED_SCORE=$(awk "BEGIN {printf \"%.1f\", $ADJ_0 + $ADJ_1 + (0.25 * ($PEN_2 + $PEN_3))}")
		BLUE_SCORE=$(awk "BEGIN {printf \"%.1f\", $ADJ_2 + $ADJ_3 + (0.25 * ($PEN_0 + $PEN_1))}")
		RED_RAW=$(awk "BEGIN {printf \"%.1f\", $OPR_0 + $OPR_1}")
		BLUE_RAW=$(awk "BEGIN {printf \"%.1f\", $OPR_2 + $OPR_3}")
		RED_AUTO=$(awk "BEGIN {printf \"%.1f\", $AUTO_0 + $AUTO_1}")
		BLUE_AUTO=$(awk "BEGIN {printf \"%.1f\", $AUTO_2 + $AUTO_3}")

		DIFF=$(awk "BEGIN {d = $RED_SCORE - $BLUE_SCORE; if (d < 0) d = -d; printf \"%.1f\", d}")
		CONF=$(awk "BEGIN {
			sig = sqrt(($DEV_0^2 + $DEV_1^2 + $DEV_2^2 + $DEV_3^2) / 2);
			if (sig < 5) sig = 5;
			z = $DIFF / sig;
			p = 1 / (1 + exp(-1.702 * z));
			c = int((p * 100) + 0.5);
			if (c > 95) c = 95;
			if (c < 50) c = 50;
			print c
		}")

		printf "Red  (%s %s & %s %s): %s pts (Blended OPR: %s | Auto: %s)\n" "$R1" "$NAME_0" "$R2" "$NAME_1" "$RED_SCORE" "$RED_RAW" "$RED_AUTO"
		printf "Blue (%s %s & %s %s): %s pts (Blended OPR: %s | Auto: %s)\n" "$B1" "$NAME_2" "$B2" "$NAME_3" "$BLUE_SCORE" "$BLUE_RAW" "$BLUE_AUTO"

		if awk "BEGIN {exit !($RED_SCORE > $BLUE_SCORE)}"; then
			printf "Predicted Winner: Red (%s & %s) by +%s pts (~%s%% confidence)\n" "$NAME_0" "$NAME_1" "$DIFF" "$CONF"
		elif awk "BEGIN {exit !($BLUE_SCORE > $RED_SCORE)}"; then
			printf "Predicted Winner: Blue (%s & %s) by +%s pts (~%s%% confidence)\n" "$NAME_2" "$NAME_3" "$DIFF" "$CONF"
		else
			printf "Predicted Winner: Tie (0.0 pts | 50%% confidence)\n"
		fi
	elif [[ "$cmd" == "name" ]]; then
		printf "%s\n" "$TEAM_NAME"
	elif [[ "$cmd" == "number" ]]; then
		printf "%s\n" "$TEAM_NUMBER"
	elif [[ "$cmd" == "school" ]]; then
		printf "%s\n" "$SCHOOL_NAME"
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
		printf "Total: %s (Rank #%s) | Auto: %s | TeleOp: %s | Endgame: %s\n" "${TOT_OPR:-N/A}" "${TOT_RANK:-N/A}" "${AUTO_OPR:-N/A}" "${DC_OPR:-N/A}" "${EG_OPR:-N/A}"
	elif [[ "$cmd" == "events" ]]; then
		printf "%s\n" "$EVENTS"
	elif [[ "$cmd" == "awards" ]]; then
		printf "%s\n" "$AWARDS"
	else
		printf "Team %s, %s from %s %s %s %s\n" "$TEAM_NUMBER" "$TEAM_NAME" "$SCHOOL_NAME" "$CITY" "$STATE" "$COUNTRY"
	fi
fi
