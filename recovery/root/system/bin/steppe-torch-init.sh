#!/system/bin/sh
# Flashlight: the rear LED is driven by the camera driver (/sys/class/camera/factory_test_flash/rear_flash), and
# camera.ko is not loaded in recovery. Load it with its dependencies from vendor_dlkm, then expose the node as
# <dir>/brightness, which is what OrangeFox's flashlight button writes (OF_FL_PATH1 in vendorsetup.sh).
# vendor_dlkm is mounted privately: modules.dep names /vendor/lib/modules, which is not there, so modprobe fails.
i=0
while [ $i -lt 150 ]; do
    grep -q "Unmounting main partitions" /tmp/recovery.log 2>/dev/null && break
    sleep 0.2
    i=$((i+1))
done

mnt=/dev/steppe_dlkm
mkdir -p $mnt /dev/steppe_torch
mount -o ro /dev/block/by-name/vendor_dlkm $mnt || { echo "steppe-torch: cannot mount vendor_dlkm" > /dev/kmsg; exit 1; }
cd $mnt/lib/modules || { umount $mnt; exit 1; }

# modules.dep lists dependencies nearest first, so load them in reverse order.
list=""
for d in $(grep "/camera.ko:" modules.dep | cut -d: -f2); do list="$d $list"; done
for p in $list /camera.ko; do
    m=${p##*/}
    n=$(echo ${m%.ko} | tr - _)
    grep -q "^$n " /proc/modules && continue
    insmod $mnt/lib/modules/$m || echo "steppe-torch: insmod $m failed" > /dev/kmsg
done
cd /
umount $mnt

ln -sf /sys/class/camera/factory_test_flash/rear_flash /dev/steppe_torch/brightness
