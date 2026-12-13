#!/usr/bin/env bash
# =========================================================================== #
# name:        h265ify.sh
# author:      botus99
# updated    : 2026-12-12
# description: re‑encode all .mkv files in the current directory to .mp4
#              using the AMD GPU VA‑API encoder with 10‑bit color depth
#
# Common video‑filters for reference (and yes, placement/order matters)
#   -vf bwdif                 # frame‑doubling bob de‑interlace
#   -vf yadif=1               # frame‑doubling yadif de‑interlace
#   -vf fieldmatch,decimate,fps=24000/1001  # 29.97 → 23.976 fps conversion
# =========================================================================== #
set -o pipefail
shopt -s nullglob

# -------------------------------------------------------------------------
# config
# -------------------------------------------------------------------------
# change this if you are using a different hardware renderer
VAAPI_DEV="/dev/dri/renderD128"

# -------------------------------------------------------------------------
# spinner (dots12 from the cli-spinners repo)
# -------------------------------------------------------------------------
spinner_frames=(
    "⢀⠀" "⡀⠀" "⠄⠀" "⢂⠀" "⡂⠀" "⠅⠀" "⢃⠀" "⡃⠀" "⠍⠀" "⢋⠀"
    "⡋⠀" "⠍⠁" "⢋⠁" "⡋⠁" "⠍⠉" "⠋⠉" "⠋⠉" "⠉⠙" "⠉⠙" "⠉⠩"
    "⠈⢙" "⠈⡙" "⢈⠩" "⡀⢙" "⠄⡙" "⢂⠩" "⡂⢘" "⠅⡘" "⢃⠨" "⡃⢐"
    "⠍⡐" "⢋⠠" "⡋⢀" "⠍⡁" "⢋⠁" "⡋⠁" "⠍⠉" "⠋⠉" "⠋⠉" "⠉⠙"
    "⠉⠙" "⠉⠩" "⠈⢙" "⠈⡙" "⠈⠩" "⠀⢙" "⠀⡙" "⠀⠩" "⠀⢘" "⠀⡘"
    "⠀⠨" "⠀⢐" "⠀⡐" "⠀⠠" "⠀⢀" "⠀⡀"
)

# -------------------------------------------------------------------------
# print newline over the oldline for the spinner
# -------------------------------------------------------------------------
print_line() {
    printf '\r\033[2K%s' "$1"
}

# -------------------------------------------------------------------------
# main
# -------------------------------------------------------------------------
files=(./*.mkv)

if ((${#files[@]} == 0)); then
    echo "No .mkv files found."
    exit 0
fi

for file in "${files[@]}"; do
    out="${file%.mkv}.mp4"
    tmp="${file%.mkv}.tmp.mp4"
    name=$(basename "$file")
    idx=0

    duration=$(ffprobe -v error \
        -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 \
        "$file" 2>/dev/null) || duration=""

    [[ $duration =~ ^[0-9]+([.][0-9]+)?$ ]] || duration=0

    ffmpeg \
        -hide_banner \
        -loglevel error \
        -nostats \
        -progress pipe:1 \
        -y \
        -vaapi_device "$VAAPI_DEV" \
        -i "$file" \
        -map 0:v -map 0:a -map_chapters 0 \
        -vf "format=p010le,hwupload" \
        -c:v hevc_vaapi -qp 27 -bf 5 \
        -c:a copy \
        -movflags +faststart \
        "$tmp" 2>/dev/null |
    while IFS='=' read -r key val; do
        case $key in
            out_time_us)
                elapsed=$(awk -v t="$val" 'BEGIN { printf "%.2f", t / 1000000 }')

                if awk -v d="$duration" 'BEGIN { exit !(d > 0) }'; then
                    percent=$(awk -v e="$elapsed" -v d="$duration" \
                        'BEGIN {
                            p = int(e / d * 100)
                            if (p > 100) p = 100
                            printf "%d", p
                        }')
                else
                    percent="?"
                fi

                spinner="${spinner_frames[idx % ${#spinner_frames[@]}]}"
                idx=$((idx + 1))
                print_line "h265-ifying $name  $spinner  ${percent}%"
                ;;
        esac
    done

    # with pipefail enabled, this is nonzero if ffmpeg failed.
    ff_status=$?

    print_line ""

    if ((ff_status == 0)); then
        mv -f -- "$tmp" "$out"
        echo "✅  $name → $(basename "$out")"
    else
        rm -f -- "$tmp"
        echo "❌  Failed: $name" >&2
    fi
done
