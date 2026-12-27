#!/bin/bash
# Recreate the tiny test clips. Only maintainers changing the fixtures need ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/../Tests/OrlaTests/Fixtures"
ffmpeg -loglevel error -y -f lavfi -i 'color=c=0x385ebb:size=96x64:rate=10:duration=0.6' \
    -f lavfi -i 'anullsrc=channel_layout=mono:sample_rate=44100' -shortest \
    -vf "drawbox=x=10:y=10:w=16:h=16:color=orange:t=fill:enable='gte(t,0.3)'" \
    -c:v libx264 -pix_fmt yuv420p -c:a aac loop.mp4
ffmpeg -loglevel error -y -i loop.mp4 -an -c copy -f ipod loop.m4v
ffmpeg -loglevel error -y -display_rotation 90 -i loop.mp4 -an -c copy portrait.mov
ffmpeg -loglevel error -y -i loop.mp4 -vn -c copy sound.mp4
