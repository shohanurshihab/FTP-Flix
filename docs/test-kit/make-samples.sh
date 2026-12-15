#!/bin/sh
# Test media for the compatibility player. Needs ffmpeg. Output goes to the current directory.
set -e
# beep + white flash together at media time 0, 3, 6 ... (A/V sync measurement, small)
ffmpeg -v error -y -f lavfi -i "color=gray:s=160x120:r=24:d=60,geq=lum='if(lt(mod(T,3),0.25),235,16)':cb=128:cr=128" \
  -f lavfi -i "sine=f=600:d=60,volume='if(lt(mod(t,3),0.25),1,0)':eval=frame" \
  -c:v libx264 -pix_fmt yuv420p -g 24 -c:a eac3 -b:a 192k beep3.mkv
# same but heavy: 720p ~6 Mbps video, 5.1 E-AC3 (reproduces slow-server starvation)
ffmpeg -v error -y -f lavfi -i "color=gray:s=1280x720:r=24:d=60,geq=lum='if(lt(mod(T,3),0.25),235,16)':cb=128:cr=128,noise=alls=40:allf=t" \
  -f lavfi -i "sine=f=600:d=60,volume='if(lt(mod(t,3),0.25),1,0)':eval=frame,aformat=channel_layouts=5.1" \
  -c:v libx264 -b:v 6M -minrate 6M -maxrate 6M -bufsize 6M -pix_fmt yuv420p -g 48 -c:a eac3 -b:a 384k beepbig.mkv
# 10-bit and 4:4:4 video (pixel-format conversion)
ffmpeg -v error -y -f lavfi -i testsrc2=s=320x240:d=6:r=24 -f lavfi -i sine=f=440:d=6 -c:v libx264 -pix_fmt yuv420p10le -profile:v high10 -c:a ac3 -shortest p10.mkv
ffmpeg -v error -y -f lavfi -i testsrc2=s=320x240:d=6:r=24 -f lavfi -i sine=f=440:d=6 -c:v libx264 -pix_fmt yuv444p -c:a ac3 -shortest p444.mkv
# H.264 + AAC MKV (remux path), 3 E-AC3 languages (track selection)
ffmpeg -v error -y -f lavfi -i testsrc2=s=320x240:d=8:r=24 -f lavfi -i sine=f=440:d=8 -c:v libx264 -c:a aac -shortest aac.mkv
ffmpeg -v error -y -f lavfi -i testsrc2=s=320x240:d=8:r=24 -f lavfi -i sine=f=330:d=8 -f lavfi -i sine=f=549:d=8 -f lavfi -i sine=f=700:d=8 \
  -map 0:v -map 1:a -map 2:a -map 3:a -c:v libx264 -c:a eac3 -metadata:s:a:0 language=tam -metadata:s:a:1 language=eng -metadata:s:a:2 language=hin -shortest eac3_3audio.mkv
echo done
