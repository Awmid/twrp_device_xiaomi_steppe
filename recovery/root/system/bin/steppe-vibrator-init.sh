#!/system/bin/sh
# TWRP's default haptics path writes /sys/class/leds/vibrator/duration and /activate. Those two files only exist after
# the led trigger is set to "transient" (stock vendor.qti.hardware.vibrator.service.rc does it at late-init; that HAL
# is not shipped in recovery). qcom-hv-haptics.ko is loaded from modules.load.recovery, so wait for its led node.
i=0
while [ ! -e /sys/class/leds/vibrator/trigger ] && [ $i -lt 150 ]; do
    sleep 0.2
    i=$((i+1))
done
if [ -e /sys/class/leds/vibrator/trigger ]; then
    echo transient > /sys/class/leds/vibrator/trigger
    echo "steppe-vibrator-init: trigger=transient after $i x 0.2 s; $(ls /sys/class/leds/vibrator | tr '\n' ' ')" > /dev/kmsg
else
    echo "steppe-vibrator-init: /sys/class/leds/vibrator never appeared" > /dev/kmsg
fi
