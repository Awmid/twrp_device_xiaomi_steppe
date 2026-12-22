#!/system/bin/sh
# Keeps the TrustZone HAL stack alive and in order during OrangeFox start-up.
#
# boot21 (2026-12-05): recovery kills every process that holds /vendor ("Killing pid ... using '/vendor' before unmount")
# twice while it sets up partitions, the second time ~0.45 s after it restarted itself and ~4 s before its metadata
# decrypt. init then respawns each killed service only after its 5 s restart timer, so qseecomd was dead when
# KeyMint was called (-8, "wrong credentials"). This loop restarts whatever is missing within ~0.3 s, qseecomd first,
# and KeyMint only once qseecomd is running (KeyMint is `disabled`+`oneshot` in zz_steppe.rc, init never respawns it).
# Do not start anything while recovery is still setting up partitions: it SIGKILLs every process that holds files under
# /vendor and then decrypts immediately (boot21 / cycle1 failures). OrangeFox logs this line when that phase is over;
# give up waiting after 10 s so a changed recovery can never leave the stack down.
i=0
while [ $i -lt 50 ]; do
    grep -q "Unmounting main partitions" /tmp/recovery.log 2>/dev/null && break
    sleep 0.2
    i=$((i+1))
done
echo "steppe-tee-supervisor: recovery partition set-up done (waited $i x 0.2 s), starting HAL stack" > /dev/kmsg
sleep 0.3

kick() {
    setprop ctl.start "$1"
    echo "steppe-tee-supervisor: started $1" > /dev/kmsg
}
st() { getprop "init.svc.$1"; }

while true; do
    if [ "$(st vendor.qseecomd)" != running ]; then
        kick vendor.qseecomd
        sleep 1
        continue
    fi
    for s in vendor.minkdaemon vendor.gatekeeper_default; do
        [ "$(st $s)" = running ] || kick $s
    done
    if [ -x /odm/bin/hw/android.hardware.weaver ] && [ "$(st vendor.miweaver)" != running ]; then
        kick vendor.miweaver
    fi
    if [ "$(st vendor.keymint-qti)" != running ]; then
        sleep 1
        [ "$(st vendor.qseecomd)" = running ] && kick vendor.keymint-qti
    fi
    sleep 0.3
done
