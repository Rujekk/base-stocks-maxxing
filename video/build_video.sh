#!/bin/bash
set -e
declare -a IMGS=(shots/app_hero.png shots/app_hero.png shots/feed.png shots/proof_cap.png shots/proof_breaker.png shots/proof_table.png)
declare -a DURS=(9.22 17.26 15.62 15.58 18.34 20.82)
declare -a FRAMES=(277 518 469 467 550 625)
for i in 0 1 2 3 4 5; do
  n=$((i+1))
  ffmpeg -y -loglevel error -loop 1 -i "${IMGS[$i]}" -i "audio/s$n.mp3" \
    -filter_complex "[0:v]scale=3840:2160:force_original_aspect_ratio=increase,crop=3840:2160,zoompan=z='min(1+0.0009*on,1.10)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${FRAMES[$i]}:s=1920x1080:fps=30,format=yuv420p[v];[1:a]apad=pad_dur=0.7,atrim=0:${DURS[$i]}[a]" \
    -map "[v]" -map "[a]" -t "${DURS[$i]}" -c:v libx264 -preset medium -crf 19 -c:a aac -b:a 160k "seg$n.mp4"
  echo "seg$n done"
done
printf "file 'seg1.mp4'\nfile 'seg2.mp4'\nfile 'seg3.mp4'\nfile 'seg4.mp4'\nfile 'seg5.mp4'\nfile 'seg6.mp4'\n" > concat.txt
ffmpeg -y -loglevel error -f concat -safe 0 -i concat.txt -c:v copy -af loudnorm=I=-16:TP=-1.5:LRA=11 -c:a aac -b:a 160k ../demo_stocks_maxxing.mp4
echo ASSEMBLED
