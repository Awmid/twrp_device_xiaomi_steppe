# twrp_device_xiaomi_steppe

TWRP device tree for the **Redmi 17 5G (`steppe`)**: Snapdragon 4 Gen 5 (`SM4850`, platform `malabar`),
Android 17 firmware (currently OS4.0.6 , might be updated regularly with updates), boot header v4, Virtual A/B with a separate `recovery` partition.

## Supported devices:
1-Redmi 17 5G

2-POCO M8x 5G

3-Redmi M100

*NB- I tested the tree on my Redmi 17 5G only for now but it should work cleanly for all these*

## Status

- Boots, touch works, `/data` successfully decrypts
- Current issue: wrong timezone, occasional rebooting, checking for other issues 
Fixes are coming now

## Testing
First flash the stock firmware that the tree was built against (currently 4.0.6) for full compatibility

Then you can check your current active slot (A or B) with:

adb reboot bootloader 

fastboot getvar current-slot

And flash only to the active slot just to make sure it works for your device then you can flash to both slots if you want:

fastboot flash recovery_a twrp.img
(replace with recovery_a with recovery_b if your active slot is B)

## Contributions 
Nocticii-W for testing and some tree bases from his repo
