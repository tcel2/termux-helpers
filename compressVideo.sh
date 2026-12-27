#!/data/data/com.termux/files/usr/bin/bash

# Check if file argument was passed; if not, ask for it
strFl="$1"
if [ -z "$strFl" ]; then
    read -rp "Enter video file path: " strFl
fi

# Strip surrounding quotes if pasted from a file manager
strFl="${strFl%\"}"
strFl="${strFl#\"}"

if [ ! -f "$strFl" ]; then
    echo "Error: File '$strFl' not found!"
    exit 1
fi

# --- 1. PROBE VIDEO METADATA ---
DURATION=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$strFl" 2>/dev/null)
WIDTH=$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of default=noprint_wrappers=1:nokey=1 "$strFl" 2>/dev/null)
HEIGHT=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of default=noprint_wrappers=1:nokey=1 "$strFl" 2>/dev/null)
CORES=$(nproc 2>/dev/null || echo 4)

# Fallback values if probe fails
DURATION=${DURATION:-30}
WIDTH=${WIDTH:-1280}
HEIGHT=${HEIGHT:-720}
DUR_INT=${DURATION%.*}
[ -z "$DUR_INT" ] || [ "$DUR_INT" -eq 0 ] && DUR_INT=1
PIXELS=$((WIDTH * HEIGHT))

# --- 2. DETECT HARDWARE ENCODERS (WITHOUT DEVICE LIST) ---
FF_ENC=$(ffmpeg -encoders 2>/dev/null)
SYS_CODECS=$(cat /vendor/etc/media_codecs*.xml /etc/media_codecs*.xml 2>/dev/null)

detect_hw() {
    local codec="$1"
    if echo "$FF_ENC" | grep -q "${codec}_mediacodec"; then
        echo "Hardware Ready (FFmpeg MediaCodec)"
    elif echo "$SYS_CODECS" | grep -iqE "(c2|omx).*${codec}.*encoder"; then
        echo "Chip Present (Software fallback in Termux)"
    else
        echo "Software CPU Only ($CORES cores)"
    fi
}

HEVC_STATUS=$(detect_hw "hevc")
VP9_STATUS=$(detect_hw "vp9")
AV1_STATUS=$(detect_hw "av1")

# --- 3. ESTIMATE ENCODING TIME ---
# Scales duration by pixel ratio (vs 480x660 baseline) and CPU core count
calc_est() {
    local base_mult="$1"
    awk -v dur="$DURATION" -v px="$PIXELS" -v cores="$CORES" -v mult="$base_mult" 'BEGIN {
        scale = (px / 316800.0) * (8.0 / cores);
        if (scale < 0.35) scale = 0.35;
        est = dur * mult * scale;
        if (est < 2) est = 2;
        printf "~%.0fs", est
    }'
}

EST_HEVC=$(calc_est "0.25")
EST_VP9=$(calc_est "0.75")
EST_AV1=$(calc_est "1.30")

echo ""
echo "File: $(basename "$strFl") (${WIDTH}x${HEIGHT}, ${DUR_INT}s)"
echo "=== 1. SELECT FORMAT ==="
echo "1) HEVC (.mp4)"
echo "   Status: $HEVC_STATUS | Est. time: $EST_HEVC"
echo "   + Fast encoding; best compatibility for WhatsApp, iOS, and mobile apps."
echo "   - Patent-encumbered (commercial licensing restrictions); limited browser support."
echo ""
echo "2) WebM / VP9 (.webm)"
echo "   Status: $VP9_STATUS | Est. time: $EST_VP9"
echo "   + 100% open & royalty-free; universal web browser support."
echo "   - Slower CPU encoding; often rejected by mobile chat apps."
echo ""
echo "3) AV1 (.mp4)"
echo "   Status: $AV1_STATUS | Est. time: $EST_AV1"
echo "   + Best compression & sharpness at tiny bitrates; 100% open & royalty-free."
echo "   - Slowest software encoding; older devices decode via CPU."
echo ""
read -rp "Choose format [1-3]: " fmtChoice

case "$fmtChoice" in
    1) EXT="mp4"; SUFFIX="hevc" ;;
    2) EXT="webm"; SUFFIX="vp9" ;;
    3) EXT="mp4"; SUFFIX="av1" ;;
    *) echo "Invalid choice. Exiting."; exit 1 ;;
esac

echo ""
echo "=== 2. SELECT VIDEO PROFILE ==="
if [ "$fmtChoice" -eq 1 ]; then
    echo "1) Static / App Instructions 🎓"
    echo "   Settings: libx265 | CRF 28 | Preset: medium | ~50–150 kbps"
    echo "   Advantage: Tiny file size, sharp UI text, fast encoding."
    echo ""
    echo "2) Movie / Camera Footage 🎥"
    echo "   Settings: libx265 | CRF 24 | Preset: fast | ~800–2500 kbps"
    echo "   Advantage: Preserves natural motion, lighting gradients, and detail."
elif [ "$fmtChoice" -eq 2 ]; then
    echo "1) Static / App Instructions 🎓"
    echo "   Settings: libvpx-vp9 | CRF 34 | cpu-used 2 | ~50–150 kbps"
    echo "   Advantage: Tiny royalty-free web video with crisp UI text."
    echo ""
    echo "2) Movie / Camera Footage 🎥"
    echo "   Settings: libvpx-vp9 | CRF 30 | cpu-used 2 | ~800–2500 kbps"
    echo "   Advantage: Smooth motion and gradients for open web playback."
else
    echo "1) Static / App Instructions 🎓"
    echo "   Settings: libsvtav1 | CRF 36 | Preset 6 | ~40–120 kbps"
    echo "   Advantage: Ultra-small file size with razor-sharp text edges."
    echo ""
    echo "2) Movie / Camera Footage 🎥"
    echo "   Settings: libsvtav1 | CRF 30 | Preset 5 | ~600–2000 kbps"
    echo "   Advantage: Maximum detail retention at low bitrates."
fi
echo ""
read -rp "Choose video option [1-2]: " vidChoice

case "$fmtChoice-$vidChoice" in
    "1-1") VID_OPTS="-c:v libx265 -crf 28 -preset medium -tag:v hvc1" ;;
    "1-2") VID_OPTS="-c:v libx265 -crf 24 -preset fast -tag:v hvc1" ;;
    "2-1") VID_OPTS="-c:v libvpx-vp9 -crf 34 -b:v 0 -deadline good -cpu-used 2 -row-mt 1" ;;
    "2-2") VID_OPTS="-c:v libvpx-vp9 -crf 30 -b:v 0 -deadline good -cpu-used 2 -row-mt 1" ;;
    "3-1") VID_OPTS="-c:v libsvtav1 -crf 36 -preset 6" ;;
    "3-2") VID_OPTS="-c:v libsvtav1 -crf 30 -preset 5" ;;
    *) echo "Invalid choice. Exiting."; exit 1 ;;
esac

echo ""
echo "=== 3. SELECT AUDIO PROFILE ==="
if [ "$fmtChoice" -eq 1 ]; then
    ACODEC_NAME="AAC"
else
    ACODEC_NAME="Opus"
fi

echo "1) No sound 🔇"
echo "   Settings: -an (strips audio track)"
echo "   Advantage: Zero audio overhead; smallest possible file size."
echo ""
echo "2) Use a looped audio file 🔁"
echo "   Settings: -stream_loop -1 | $ACODEC_NAME 96k | -shortest"
echo "   Advantage: Repeats background track seamlessly until video ends."
echo ""
echo "3) Music / Rich Audio 🎵"
echo "   Settings: $ACODEC_NAME Stereo | 128 kbps"
echo "   Advantage: Preserves high frequencies and stereo separation."
echo ""
echo "4) Just Voice / Narration 🎙️"
echo "   Settings: $ACODEC_NAME Mono | 48 kbps"
echo "   Advantage: Crystal-clear speech at less than half the audio size."
echo ""
read -rp "Choose audio option [1-4]: " audChoice

case "$audChoice" in
    1)
        AUD_OPTS="-an"
        ;;
    2)
        read -rp "Paste path to audio file: " audFl
        audFl="${audFl%\"}"
        audFl="${audFl#\"}"
        if [ ! -f "$audFl" ]; then
            echo "Error: Audio file '$audFl' not found!"
            exit 1
        fi
        MAP_OPTS="-map 0:v:0 -map 1:a:0 -shortest"
        if [ "$fmtChoice" -eq 1 ]; then
            AUD_OPTS="-c:a aac -b:a 96k"
        else
            AUD_OPTS="-c:a libopus -b:a 96k"
        fi
        ;;
    3)
        if [ "$fmtChoice" -eq 1 ]; then
            AUD_OPTS="-c:a aac -b:a 128k"
        else
            AUD_OPTS="-c:a libopus -b:a 128k"
        fi
        ;;
    4)
        if [ "$fmtChoice" -eq 1 ]; then
            AUD_OPTS="-c:a aac -ac 1 -b:a 48k"
        else
            AUD_OPTS="-c:a libopus -ac 1 -b:a 48k"
        fi
        ;;
    *)
        echo "Invalid choice. Exiting."
        exit 1
        ;;
esac

OUT_FILE="${strFl%.*}_${SUFFIX}.${EXT}"

echo ""
echo "Compressing '$strFl' -> '$OUT_FILE'..."
START_TS=$(date +%s)

if [ "$audChoice" -eq 2 ]; then
    ffmpeg -i "$strFl" -stream_loop -1 -i "$audFl" $MAP_OPTS $VID_OPTS $AUD_OPTS "$OUT_FILE"
else
    ffmpeg -i "$strFl" $VID_OPTS $AUD_OPTS "$OUT_FILE"
fi

if [ $? -eq 0 ]; then
    END_TS=$(date +%s)
    ELAPSED=$((END_TS - START_TS))
    echo ""
    echo "✅ Done in ${ELAPSED}s! Saved to: $OUT_FILE"
    ls -lh "$strFl" "$OUT_FILE"

    if command -v termux-media-scan >/dev/null 2>&1; then
        termux-media-scan "$OUT_FILE"
    fi

    if command -v termux-tts-speak >/dev/null 2>&1; then
        termux-tts-speak "termux video compression finished"
    fi
else
    echo ""
    echo "❌ FFmpeg encountered an error."
fi
