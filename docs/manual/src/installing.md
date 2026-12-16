# Installing alethiometer

`alethiometer`, the Framework Laptop 13, is installed from a USB stick that this
flake builds (`nixosConfigurations.installer`). The stick holds a minimal
NixOS live system, the flake's source and an `install-alethiometer` script.
It holds no secrets and not the system itself: the installer builds that from
the binary cache, so installing needs a network.

## Building the image

From the checkout, on any machine with Nix:

```sh
nix build .#nixosConfigurations.installer.config.system.build.isoImage
ls result/iso/
```

The image is `result/iso/alethiometer-installer-*.iso`. It carries the source
as it is in the working tree, uncommitted changes included (untracked files
are left out, as in any flake build). Commit and push first, so the new
machine's `~/dots` can be attached to its git history.

## Writing the stick

Find the stick, check its size and model, and make sure none of its
partitions are mounted:

```sh
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS
```

Then write the image over the whole device (`/dev/sdX`, not a partition like
`/dev/sdX1`); this erases the stick:

```sh
sudo dd if=result/iso/alethiometer-installer-*.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

## Booting it

1. In the firmware setup (F2 at power-on), turn off Secure Boot: the NixOS
   image isn't signed for it. It is under Security → Secure Boot →
   Enforce Secure Boot. With it on, the stick shows in the boot menu but
   won't boot.
2. Plug in the stick and pick it from the boot menu (F12 at power-on). A
   USB-A stick needs an adapter or a USB-A Expansion Card: the firmware
   may not see a stick behind a dock or a monitor's hub.

The live system logs in as `nixos` without a password.

## Installing

1. Connect to wifi with `sudo nmtui` (or plug in an Ethernet adapter).
2. Run the installer as root:

   ```sh
   sudo install-alethiometer
   ```

It then:

1. Partitions and formats the internal NVMe drive with disko, from the layout
   in `modules/hosts/alethiometer/_disko.nix`: an EFI partition and a LUKS
   container with btrfs subvolumes for `/`, `/nix`, `/home`, `/persist` and
   swap. disko lists what it will erase and asks before wiping, then
   `cryptsetup` asks for the disk passphrase twice.
2. Runs `nixos-install --flake <source>#alethiometer`. Root gets no
   password; `cgeorgii` uses `sudo`.
3. Creates the machine's sops key in `/var/lib/sops-nix/key.txt` on the new
   disk, and prints its public key. Write it down, or take it from that file
   after the first boot.
4. Copies the source to `~/dots`, fetches the history from GitHub and points
   `master` at the commit the image was built from, so `git status` shows
   only what the image had uncommitted.
5. Saves the machine's hardware report to
   `~/dots/modules/hosts/alethiometer/facter.json` (see Hardware below).
6. Asks for `cgeorgii`'s password.

Reboot and remove the stick. The desktop works from the first boot; the
secrets don't yet, see below.

## After the first boot

### Secrets

Until the machine's key is a recipient in `.sops.yaml`, sops-nix can't
decrypt anything: activation reports each secret it couldn't decrypt, and
the work VPN key and the read-only git tokens stay missing. Everything else
works. The installer already made the key, so start at step 2 of
[Setting up a new machine](secrets.md#setting-up-a-new-machine):

1. On a machine with my sops key (coco), add the printed public key to
   `.sops.yaml` as `&alethiometer` and list it under the creation rule's
   `age` recipients.
2. Re-encrypt every secret for it, then commit and push:

   ```sh
   find modules -name '*.sops' -exec sops updatekeys -y {} \;
   ```

3. On alethiometer, pull and rebuild:

   ```sh
   git -C ~/dots pull
   sudo nixos-rebuild switch --flake ~/dots#alethiometer
   ```

To read the public key again: `sudo age-keygen -y /var/lib/sops-nix/key.txt`
(with `nix shell nixpkgs#age` if `age` isn't installed).

### Hardware

`_hardware.nix` in `modules/hosts/alethiometer/` was written by hand, before
the machine could be booted. The installer also saved the machine's hardware
report, from `nixos-facter`, beside it as `facter.json`, untracked, and the
report replaces it:

1. In `configuration.nix`, replace the `./_hardware.nix` import with
   `hardware.facter.reportPath = ./facter.json;`, delete `_hardware.nix`,
   and `git add` the report.
2. Rebuild, check that everything still works, and commit.
3. Set `programs.captive-browser.interface` to the wifi interface from
   `ip link`, as coco does, if it's wanted here too.
