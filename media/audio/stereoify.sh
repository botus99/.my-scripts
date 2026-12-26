#!/usr/bin/env bash
# ============================================================================ #
# name:        stereoify.sh
# author:      botus99
# updated    : 2026-12-12
# description: for converting surround sound media to stereo
# ============================================================================ #
set -o pipefail
shopt -s nullglob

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
        -i "$file" \
        -map 0:v -map 0:a -map_chapters 0 \
        -c:v copy \
        -c:a aac -ac 2 -q:a 0.75 \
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
                print_line "stereo-ifying $name  $spinner  ${percent}%"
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
