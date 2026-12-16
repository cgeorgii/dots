{ self, inputs, ... }:

{
  # The image carries this flake's source and alethiometer's disk script, not
  # its system: `install-alethiometer` builds that from the binary cache, so
  # the stick stays small and installing needs a network. No secrets are on
  # it; the machine's sops key is made on the new disk.
  # [ref:1.7-alethiometer-host]
  flake.modules.nixos.installer =
    {
      lib,
      pkgs,
      ...
    }:
    let
      target = self.nixosConfigurations.alethiometer.config;
      user = "cgeorgii";
      home = target.users.users.${user}.home;

      # The commit the image was built from, to attach ~/dots to its history
      rev = self.rev or (lib.removeSuffix "-dirty" (self.dirtyRev or ""));

      install-alethiometer = pkgs.writeShellApplication {
        name = "install-alethiometer";
        runtimeInputs = with pkgs; [
          age
          git
          util-linux
          nixos-facter
          nixos-install-tools
        ];
        text = ''
          src=${self}
          rev=${rev}

          if [[ $EUID != 0 ]]; then
            echo "install-alethiometer: run it as root (sudo install-alethiometer)" >&2
            exit 1
          fi

          if ! getent hosts cache.nixos.org >/dev/null; then
            echo "install-alethiometer: no network; connect with nmtui first" >&2
            exit 1
          fi

          lsblk -o NAME,SIZE,MODEL,TYPE,MOUNTPOINTS
          echo
          echo "Partitioning ${target.disko.devices.disk.main.device} for alethiometer."
          echo "disko asks before erasing it, then asks for the new disk passphrase."
          ${lib.getExe target.system.build.destroyFormatMount}

          nixos-install --root /mnt --flake "$src#alethiometer" --no-root-passwd --no-channel-copy

          # The machine's sops key, made here so it never exists anywhere else.
          # Secrets decrypt once its public key is a recipient: see the manual.
          install -d -m 700 /mnt/var/lib/sops-nix
          (umask 077 && age-keygen -o /mnt/var/lib/sops-nix/key.txt 2>/dev/null)
          pubkey=$(age-keygen -y /mnt/var/lib/sops-nix/key.txt)

          # The checkout every out-of-store dotfile link points into
          dots=/mnt${home}/dots
          cp -r "$src" "$dots"
          chmod -R u+w "$dots"
          git -C "$dots" init -q -b main
          # No push URL: the git feature's pushInsteadOf sends pushes over SSH,
          # and an explicit one would be rewritten back to HTTPS by insteadOf.
          # [ref:1.6-github-readonly-fetch]
          git -C "$dots" remote add origin https://github.com/cgeorgii/dots.git
          if [[ -n $rev ]] && git -C "$dots" fetch -q origin \
            && git -C "$dots" cat-file -e "$rev^{commit}" 2>/dev/null; then
            # Point main at the image's commit and leave the files as they
            # are, so changes the image had over it show as uncommitted.
            git -C "$dots" reset -q "$rev"
            git -C "$dots" branch -q -u origin/main
          else
            echo "$dots has no git history: the image's commit (''${rev:-unknown}) isn't on origin."
          fi

          # The machine's hardware report, over the committed one, so a
          # reinstall shows hardware changes as a diff.
          nixos-facter -o "$dots/modules/hosts/alethiometer/facter.json"
          nixos-enter --root /mnt -c "chown -R ${user}:users ${home}"

          echo "Password for ${user}:"
          until nixos-enter --root /mnt -c "passwd ${user}"; do
            echo "Try again."
          done

          echo
          echo "Installed. The machine's sops public key, to add to .sops.yaml:"
          echo "  $pubkey"
          echo "It is also in /mnt/var/lib/sops-nix/key.txt. Reboot when ready."
        '';
      };
    in
    {
      # Flakes, and the caches the installed system uses (noctalia's)
      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        inherit (target.nix.settings) substituters trusted-public-keys;
      };

      # nmtui is friendlier for wifi than wpa_cli. NetworkManager drives the
      # image's wpa_supplicant over D-Bus, so wireless stays enabled.
      networking.networkmanager.enable = true;

      environment.systemPackages = [
        install-alethiometer
        inputs.disko.packages.${pkgs.stdenv.hostPlatform.system}.disko
        pkgs.git
      ];

      # The source, for reading or installing by hand
      environment.etc.dots.source = self;

      image.baseName = lib.mkForce "alethiometer-installer";
    };
}
