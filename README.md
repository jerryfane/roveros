<p align="center">
  <img src="docs/assets/hero.png" alt="RoverOS: your agents, out in the world" width="100%">
</p>

<p align="center">
  <b>An operating system that turns a pocket phone into a field device for your AI agents.</b><br>
  Your agents live on your servers. The Rover goes where you go, and lets them touch the world around you.
</p>

<p align="center">
  <a href="#status">Status: building in public</a> ·
  <a href="docs/DESIGN.md">Design</a> ·
  <a href="#build-it">Build it</a> ·
  <a href="#hardware">Flash a phone</a> ·
  <a href="LICENSE">Apache-2.0</a>
</p>

---

<p align="center">
  <a href="docs/assets/roveros-teaser.mp4"><img src="docs/assets/teaser.gif" alt="RoverOS teaser: the Dot screens in motion" width="100%"></a>
  <br><sub>▶ <a href="docs/assets/roveros-teaser.mp4">Watch the 30-second teaser with sound</a> (MP4, 6 MB)</sub>
</p>

In 2014 a video game imagined a phone that could read a whole city. RoverOS is
the real, smaller, useful version: a phone that stays on your private network
and hands your agents the devices near it.

You get on the bike. An agent on your home server SSHes into the Rover in your
pocket, connects to the bike and the heart-rate strap over Bluetooth, and
coaches you through the ride. Later the engine light comes on; another agent
reads the car's diagnostic port through the same Rover and tells you what it
means. One switch on the Rover cuts them all off.

<p align="center">
  <img src="docs/assets/screens.png" alt="RoverOS screens: home, nearby devices, a live device, raw access" width="100%">
</p>

<p align="center"><sub>Design preview of the Rover's own screens, in the <a href="docs/DESIGN.md#visual-style-dot">Dot</a> style. <a href="docs/ui/dot-preview.html">Open the animated version</a> (download, then open in a browser).</sub></p>

## How it works

<p align="center">
  <img src="docs/assets/how-it-works.png" alt="Agents on your machines reach the Rover over SSH on Tailscale; the Rover reaches nearby devices over Bluetooth, USB and Wi-Fi" width="100%">
</p>

- **Agents don't run on the Rover.** They run where they already live and reach
  the Rover over [Tailscale](https://tailscale.com). It works over 4G as well as
  Wi-Fi, so the Rover is reachable wherever it is.
- **Raw access, not an API.** An agent gets a shell with Bluetooth, USB, serial
  and the network passed through, and brings its own code for each device.
  Nothing to integrate per device.
- **Tailnet only.** Nothing listens on mobile data, Wi-Fi or the hotspot.
  Tailscale rules and SSH keys decide which machines get in.
- **You stay in charge.** A switch per channel, one master switch for all of them,
  and a log of who connected and when.
- **You talk to your agents on its screen.** The Rover boots straight into
  [HerdrUp](https://github.com/jerryfane/herdrup-desktop), the app for talking to
  your agents.

## What makes it an OS, not an app

| Property | What it means |
|---|---|
| **Read-only system** | The root filesystem is mounted read-only. State lives on a separate data partition: Tailscale, Wi-Fi, Bluetooth pairings, SSH host key, logs. |
| **One purpose** | No desktop, no app store, no package manager on the device. It boots into one full-screen app under the [cage](https://github.com/cage-kiosk/cage) compositor. |
| **Debian userland, phone kernel** | Debian (glibc) for everything you see; the phone's own kernel, modules and firmware from [postmarketOS](https://postmarketos.org). |
| **Built and booted in CI** | Every change builds the image from scratch, boots it in a virtual phone, checks every service, and screenshots the screen at 20 s, 90 s and 3 min. |
| **Pinned inputs** | HerdrUp, the phone kernel, firmware and bootloader are pinned by version and SHA-256. |

## Status

RoverOS is being built in public. It does not run on a real phone yet.

| Piece | Where it stands |
|---|---|
| ✅ Image that boots into HerdrUp, full-screen at phone size | Runs in a virtual phone; checked on every change |
| ✅ Read-only root, data partition, persistent device identity | |
| ✅ Tailscale, key-only SSH, firewall that only trusts the tailnet | Joining a real tailnet waits for the first phone |
| ✅ Flashable images for four Snapdragon 730/732G Xiaomi phones | Build and pass structure checks; not booted on hardware yet |
| 🚧 First boot on a phone | The first phone delivered was the wrong model (a MediaTek 5G one); waiting for a replacement |
| 🚧 Raw device access for agents | Next |
| ⏳ The Rover's own screens (panel, lock, home) | Designed, see above |
| ⏳ A/B updates, disk encryption, first-boot setup | Later |

The full plan, open questions and every decision are in
[docs/DESIGN.md](docs/DESIGN.md).

## Hardware

RoverOS runs on phones whose [postmarketOS](https://wiki.postmarketos.org/wiki/Devices)
port has Wi-Fi, Bluetooth, USB host and GPU working. Today that means the
Xiaomi phones built on the Snapdragon 730/732G (SM7150), which share one
kernel ([flashing guide](docs/FLASHING-SM7150.md)):

| Phone | Target | Model |
|---|---|---|
| Redmi Note 10 Pro, 4G version | `sweet` | M2101K6G |
| POCO X3 NFC | `surya` | M2007J20CG, M2007J20CI |
| Mi 9T / Redmi K20 | `davinci` | M1903F10G, M1903F10A, M1903F10C |
| Mi Note 10 / Mi CC9 Pro | `tucana` | M1910F4G, M1910F4E |

and the POCO F3 (Snapdragon 870), on a kernel RoverOS builds itself from the
community port ([`kernel/alioth/`](kernel/alioth); [flashing
guide](docs/FLASHING-ALIOTH.md)). Its mobile data does not work yet.

| Phone | Target | Model |
|---|---|---|
| POCO F3 | `alioth` | M2012K11AG |

Check the model inside the phone, not the box: the Redmi Note 10 Pro 5G and
the POCO X3 Pro look alike and will not work. None of these has booted
RoverOS on real hardware yet.

More phones are added as files in [`image/targets/`](image/targets).

## Build it

You need Docker. On an x86-64 host, Linux 6.7 or later: arm64 programs run
through qemu-user inside the build's own namespace, so your host is not changed.

```sh
tools/build.sh out        # build the virtual-phone image
tools/boot-test.sh out    # boot it headless, check services, save screenshots
tools/run-vm.sh out       # boot it in a 720×1560 window (needs qemu-system-aarch64)
```

For a phone, e.g. the POCO X3 NFC:

```sh
ROVER_TARGET=surya tools/build.sh out-surya
tools/check-phone-image.sh out-surya surya
```

Then follow the phone's flashing guide (see [Hardware](#hardware)). It erases the
phone. `tools/add-ssh-key.sh` lets your key in before flashing; afterwards the
phone shows up as a network adapter on its USB cable, and you can
`ssh rover@172.16.42.1`.

<details>
<summary>Development images</summary>

A development image opens SSH on every interface for one key, so you can reach
the virtual phone at `127.0.0.1:2222`. Never put one on a phone you carry.

```sh
ROVER_DEV=1 ROVER_DEV_SSH_KEY="$(cat ~/.ssh/id_ed25519.pub)" tools/build.sh out
tools/run-vm.sh out
ssh -p 2222 rover@127.0.0.1
```

</details>

## Repository

```
image/          what goes into the image
  targets/      one file per device (vm, sweet, surya, davinci, tucana, alioth; common/ is shared)
  overlay/      files copied into the root: services, firewall, kiosk, boot hooks
  packages      Debian packages
kernel/         kernels RoverOS builds itself (tools/build-kernel.sh)
tools/          build, boot-test, run the VM, check a phone image, build a kernel
docs/           design, flashing guides, the Dot UI reference
```

## A word on safety

Raw access means an agent can send any command to any device it can reach,
including a car's diagnostic port. Nothing on the Rover stops a harmful command;
only the agent's instructions do. Give access only to machines you trust, keep
the master switch close, and read [the design's accepted risks](docs/DESIGN.md#how-agents-reach-nearby-devices).

## License

[Apache-2.0](LICENSE). Phone kernels and firmware come from postmarketOS and
Alpine under their own licences.
