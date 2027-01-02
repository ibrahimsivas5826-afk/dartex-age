#!/bin/bash
P=com.dartex.ilk_nesil
adb root; sleep 4; adb wait-for-device; adb logcat -G 16M; adb logcat -c
adb install -r app.apk
(adb logcat -v time | grep --line-buffered -E 'TESHIS|FATAL|F/DEBUG|Fatal signal|has died|OutOfMem|E/flutter|MediaPlayerNative|SoundPool|Too many' | grep --line-buffered -v google | sed -u 's/^/LOG: LC /' | awk '{k=substr($0,35,60); if (c[k]++<4 || /TESHIS|FATAL|DEBUG|died/) {print; fflush()}}') &
adb shell am start -W -n $P/.MainActivity
for i in $(seq 1 34); do sleep 18
 pid=$(adb shell pidof $P); m=$(adb shell pidof mediaserver); x=$(adb shell pidof media.extractor)
 [ $i = 5 ] && adb shell dumpsys media.audio_flinger | grep -E 'Standby: no|active track|Total writes' | head -5 | sed 's/^/LOG: SES /'
 echo "LOG: $i pid=$pid thr=$(adb shell ls /proc/$pid/task 2>/dev/null | wc -l) fd=$(adb shell ls /proc/$pid/fd 2>/dev/null | wc -l) mediafd=$(adb shell ls /proc/$m/fd | wc -l) extfd=$(adb shell ls /proc/$x/fd 2>/dev/null| wc -l) $(adb shell dumpsys meminfo $P | grep -E 'TOTAL PSS|Local Binders|Proxy Binders' | tr -s ' ' | cut -c1-80 | tr '\n' ';')"
 [ -z "$pid" ] && { echo "LOG: KAPANDI"; break; }
done
adb shell dumpsys activity exit-info $P | head -30
adb logcat -d -b crash | tail -60 | sed 's/^/LOG: CR /'
