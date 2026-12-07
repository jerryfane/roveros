# Installing RoverOS on a POCO F3 (alioth)

| Phone | Target | Model to accept |
|---|---|---|
| POCO F3 (global) | `alioth` | M2012K11AG |

The Redmi K40 (M2012K11AC) is the same phone for China, but Xiaomi no longer
lets China phones unlock. The POCO F3 GT (ares) is a different, MediaTek
phone.

**Check the inside, not the label.** Under Android, with USB debugging on:

```sh
adb shell getprop ro.product.device   # must print alioth
adb shell getprop ro.product.model    # M2012K11AG
adb shell getprop ro.soc.model        # SM8250
```

Not yet tested on a real phone. Expected to work, as in the community
postmarketOS port this target follows: screen, touch, USB networking, Wi-Fi,
Bluetooth, GPU. Not yet: mobile data (the SDX55 modem needs services RoverOS
does not have), sound, sensors.

Installing erases the phone. Nothing on it survives.

## 1. Unlock the bootloader (once)

Xiaomi decides who may unlock, and when.

1. The Xiaomi (Mi) account must be **at least 30 days old**. Sign in to it on
   the phone.
2. Settings → About phone → tap "OS version" (or "MIUI version") seven times
   to turn on Developer options. In Settings → Additional settings →
   Developer options, turn on "OEM unlocking".
3. Install the **Xiaomi Community** app, sign in with the same account, open
   Me → Unlock bootloader and apply. Xiaomi accepts a limited number of
   applications a day, from 00:00 Beijing time (16:00 UTC, 20:00 in the UAE);
   apply right then, and again the next day if it is full.
4. Turn Wi-Fi off, with a SIM card's mobile data on (the POCO F3 has no
   eSIM), then Developer options → "Mi Unlock status" → "Add account and
   device". "Couldn't add, go to Mi Community" means step 3 is not approved
   yet.
5. Wait the period Xiaomi shows (72 to 168 hours, sometimes more). Do not sign
   out of the account meanwhile: that restarts it.
6. Then, on a Windows computer: install Xiaomi's Mi Unlock tool, power the
   phone off, hold Volume down + Power until "FASTBOOT" appears, connect it
   by USB, and run the tool. The phone erases itself and reboots.

## 2. Get the RoverOS files

From the latest successful `image` run on `main` in this repository
(Actions → image → artifact `rover-alioth`): `rover.img.zst`, `boot.img`,
`SHA256SUMS`.

```sh
zstd -d rover.img.zst
sha256sum -c SHA256SUMS
```

Then let your SSH key log in (this changes `rover.img`, so check the sums
first). There is no other way in yet: first-boot setup is not built.

```sh
tools/add-ssh-key.sh rover.img ~/.ssh/id_ed25519.pub alioth
```

You need `fastboot` (Android platform tools; on a Mac: `brew install
android-platform-tools`; on Debian: `apt install fastboot`).

## 3. Flash

Phone in fastboot mode (power off, then Volume down + Power), connected by USB:

```sh
fastboot erase dtbo_b
fastboot flash boot_b boot.img
fastboot flash userdata rover.img
fastboot set_active b
fastboot reboot
```

The phone has two boot slots. RoverOS goes in slot b; slot a keeps Android's
boot image. `dtbo_b` is erased because Android's device tree additions do not
fit RoverOS's kernel. Once RoverOS has started, it marks slot b as good
(qbootctl); a slot that never gets the mark is given up after a few starts,
and the phone falls back to slot a.

## 4. First boot

Expected: the "unlocked" warning and the POCO logo, then a few seconds of
black, then HerdrUp full-screen. If it stops earlier, a photo of the screen
is what helps most.

## 5. Log in over the USB cable

With the phone still connected, RoverOS shows up on the computer as a USB
network adapter. The Rover is `172.16.42.1`; give the computer's side an
address and log in with the key from step 2:

```sh
ip -br link                                   # find the new interface, e.g. usb0 or enx…
sudo ip address add 172.16.42.2/24 dev <it>
ssh rover@172.16.42.1
```

Only SSH is open on this link. Wi-Fi and the hotspot let nothing in;
Tailscale lets in your tailnet once the Rover has joined it.

## Back to Android

Flash Xiaomi's fastboot ROM for this model with Mi Flash. The bootloader stays
unlocked.
