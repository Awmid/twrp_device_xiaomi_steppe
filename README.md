# twrp_device_xiaomi_steppe

TWRP device tree for the **Redmi 17 5G (`steppe`)**: Snapdragon 4 Gen 5 (`SM4850`, platform `malabar`),
Android 17 firmware (currently OS4.0.6 , might be updated regularly with updates), boot header v4, Virtual A/B with a separate `recovery` partition.


## Status

- Boots, touch works, `/data` (metadata encryption + FBE) successfully decrypts
- Current issue: USB drops after decrypting, working on the fix 
- The newest ramdisk fixes (persist mount, KeyMint start ordering) aren't yet verified on a boot.


## Testing

you can check your current active slot (A or B) then flash only to the active slot just to make sure it works for your device then you can flash to both slots 
