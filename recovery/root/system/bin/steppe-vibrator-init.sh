#!/system/bin/sh
# OrangeFox's default haptics path writes /sys/class/leds/vibrator/duration and /activate. Those two files only exist after
# the led trigger is set to "transient" (stock vendor.qti.hardware.vibrator.service.rc does it at late-init; that HAL
# is not shipped in recovery; it does not set `state` either, because it drives the motor through its own effect code).
# qcom-hv-haptics.ko is loaded from modules.load.recovery, so wait for its led node.
i=0
while [ ! -e /sys/class/leds/vibrator/trigger ] && [ $i -lt 150 ]; do
    sleep 0.2
    i=$((i+1))
done
if [ -e /sys/class/leds/vibrator/trigger ]; then
    echo transient > /sys/class/leds/vibrator/trigger
    # ledtrig-transient pulses to the level in `state` and then to the opposite. `state` defaults to 0 here, which made
    # every recovery tap switch the motor OFF for 80 ms and then ON FOREVER (2026-12-08 test). It must be 1.
    echo 1 > /sys/class/leds/vibrator/state
    echo "steppe-vibrator-init: trigger=transient after $i x 0.2 s; $(ls /sys/class/leds/vibrator | tr '\n' ' ')" > /dev/kmsg
else
    echo "steppe-vibrator-init: /sys/class/leds/vibrator never appeared" > /dev/kmsg
fi
