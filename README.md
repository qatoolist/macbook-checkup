# macbook-checkup

A single-file Bash script that runs on a MacBook you're thinking of buying
second-hand and tells you whether it's worth the asking price.

It checks the things software *can* see — ownership locks, battery wear,
storage health, signs of a non-genuine handover — and prints a clear
**BUY / CAUTION / AVOID** verdict with the reasons. It also ends with a
checklist of things you have to verify with your own eyes and hands.

No installs needed. Uses only tools that ship with macOS.

## Quick start

```bash
# On the Mac you're inspecting:
curl -fsSL https://raw.githubusercontent.com/qatoolist/macbook-checkup/main/macbook-checkup.sh -o macbook-checkup.sh
chmod +x macbook-checkup.sh
./macbook-checkup.sh
```

Or clone:

```bash
git clone https://github.com/qatoolist/macbook-checkup.git
cd macbook-checkup
./macbook-checkup.sh
```

For a deeper check, run with `sudo` — it can then read Touch ID enrollments
and the Secure Boot policy.

## Options

```
./macbook-checkup.sh                 # colored, full report (default)
./macbook-checkup.sh --no-color      # plain output, good for piping or saving
./macbook-checkup.sh --quiet         # only the verdict (useful in scripts)
sudo ./macbook-checkup.sh            # also reads Touch ID + Secure Boot policy
./macbook-checkup.sh --help          # this list
```

## What it checks

| Section | Key checks |
|---|---|
| Identity | Marketing name, model identifier, model number, serial, hardware UUID, provisioning UDID, boot ROM, SMC, Wi-Fi / Bluetooth MAC, prefilled Apple coverage URL |
| Ownership locks | Activation Lock, MDM enrollment, NVRAM DEP keys, iCloud sign-in |
| Wipe state | User account count, Touch ID enrollment, saved Wi-Fi networks, paired Bluetooth devices, login keychain, Time Machine destinations, FileVault |
| Genuine parts | Battery vendor, built-in display panel, pointer to Settings UI for the definitive check |
| Battery | Cycle count vs design limit, max capacity %, condition, current charge / source |
| Memory & swap | Total RAM, type (LPDDR5 / DDR4), speed, in-use / free / wired / compressed, swap usage, memory pressure |
| Storage | Boot disk, media name, size, **SSD vs HDD**, interface (Apple Fabric / NVMe / SATA), SMART status, TRIM, free space, APFS snapshots |
| Graphics | GPU chipset, cores, VRAM, Metal support, attached external displays |
| System health | SIP, Gatekeeper, Secure Boot policy, kernel panic count (30 d), total crash reports (30 d), uptime, original setup date, macOS support window estimate |
| Connectivity | Wi-Fi card + supported standards, Bluetooth chip + firmware, Thunderbolt / USB buses, camera, audio |

At the end you get a colored verdict, a list of hard reasons, a list of
cautions you can use to negotiate the price, and a hands-on checklist for
the things software cannot detect.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | BUY — no failures, at most one warning |
| 1 | CAUTION — multiple warnings, no failures |
| 2 | AVOID — at least one hard failure |
| 3 | could not run (wrong platform, etc.) |

## What it can *not* see

These need a hands-on check (the script prints this list at the end too):

* Dead pixels, backlight bleed, screen burn-in
* Hinge wobble, dents, lifting feet, bezel gaps from a screen swap
* Every key on the keyboard, force-click in every corner of the trackpad
* Each USB-C / Thunderbolt / HDMI / SD / headphone port with a real cable
* Speakers (L/R balance, buzz), microphones, camera at multiple angles
* "Genuine Apple Parts" verdict for battery / display / camera / Touch ID /
  top case — Apple only surfaces this in *System Settings → General →
  About → More Info → System Report*

## Privacy note

The report prints the Mac's **serial number, hardware UUID, provisioning
UDID, and MAC addresses** — that's the point of the script, since the
buyer needs them to cross-check with Apple and the seller's receipt.

If you save or share the output (a marketplace dispute, a forum post, a
screenshot), remember those identifiers are personal to the device. Treat
them like a license plate, not a public ID.

## License

MIT. See [LICENSE](LICENSE).

## Contributing

Bug reports and PRs welcome — especially for older Mac models where the
heuristics (battery cycle limits, model-year mapping for the macOS support
window) may need tuning.
