#!/usr/bin/env python3
"""Make OrangeFox apply TW_OVERRIDE_SYSTEM_PROPS BEFORE it decrypts /data (called by tools/fox-build.sh).

usage: fox-patch-override.py <bootable/recovery dir>

OrangeFox runs the override in process_recovery_mode(), after Setup_Fstab_Partitions() has already tried the
metadata decrypt, so KeyMint saw the build's fallback patch level. On a ROM newer than the build the TA answers
"upgrade", the upgrade is a downgrade (INVALID_ARGUMENT) and /data never decrypts. TWRP twrp-16.0 runs the same
block before SetupFstabPartitions(); this moves it to the same place. Fails loudly if the source changed.
"""
import pathlib, sys

START = '// We are doing this here to allow super partition to be set up prior to overriding properties'
END = '#endif // defined(TW_INCLUDE_LIBRESETPROP)'
CALL = 'if (!startup.Get_Fastboot_Mode()) PartitionManager.Setup_Fstab_Partitions(true);'
FUNC = 'static void Fox_Override_Props_Early()'
MODE = 'static void process_recovery_mode('

def die(msg):
    sys.exit('fox-patch-override: ' + msg)

path = pathlib.Path(sys.argv[1]) / 'twrp.cpp'
src = path.read_text()
if FUNC in src:
    print('fox-patch-override: already applied')
    sys.exit(0)
for marker in (START, END, CALL, MODE):
    if src.count(marker) != 1:
        die('expected exactly one "%s" in %s, found %d' % (marker, path, src.count(marker)))
a = src.index(START)
b = src.index(END) + len(END)
if not src.index(MODE) < a < b < src.index(CALL):
    die('unexpected layout in %s; check whether upstream already moved the override' % path)
block = src[a:b]
src = src[:a] + src[b:]
src = src.replace(MODE, FUNC + ' {\n' + block + '\n}\n\n' + MODE)
src = src.replace(CALL, 'if (!startup.Get_Fastboot_Mode()) {\n\t\tFox_Override_Props_Early();\n\t\t'
                  'PartitionManager.Setup_Fstab_Partitions(true);\n\t}')
path.write_text(src)
print('fox-patch-override: property override now runs before decryption')
