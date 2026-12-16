{
  self,
  inputs,
  config,
  lib,
  ...
}:

let
  readonly-hosts = config.git-readonly-hosts;

  # Development VMs [ref:1.2-agent-vms]. `sshPort` is on coco's loopback and
  # must match the Host blocks in [file:modules/system/security/ssh-config];
  # `forges` are the hosts of `git-readonly-hosts` whose read-only token the
  # VM gets; `onlyVia`, if set, is the one interface its traffic may leave
  # coco through.
  vms = {
    personal = {
      sshPort = 2201;
      mac = "02:00:00:00:01:01";
      forges = [ "github.com" ];
      modules = [ ];
      onlyVia = null;
    };
    work = {
      sshPort = 2202;
      mac = "02:00:00:00:01:02";
      forges = [ "gitlab.helmsauer-it-solutions.org" ];
      modules = [ self.modules.nixos.work-ca ];
      # The work VPN's tunnel, named in [file:modules/work/_vpn.nix]
      onlyVia = "tun-work";
    };
  };

  # Each VM's QEMU runs as its own user. With user networking the VM's
  # connections are that QEMU's sockets on coco, so the firewall tells the
  # VMs apart by it, and one VM's QEMU can't read the other's token.
  qemu-user = name: "microvm-${name}";

  # One sops secret per VM and forge, readable by that VM's QEMU
  token-secret = name: forge: "dev-vm/${name}/${forge}";
  vm-tokens = lib.concatLists (
    lib.mapAttrsToList (name: vm: map (forge: { inherit name forge; }) vm.forges) vms
  );

  # Lets a VM's traffic out only through `onlyVia` and loopback (ssh from
  # coco, DNS through coco's resolver), and rejects the rest, so with the
  # tunnel down the VM has no network at all.
  egress-chain = name: "dev-vm-${name}";
  restrict-egress = name: iface: ''
    ip46tables -N ${egress-chain name} 2>/dev/null || ip46tables -F ${egress-chain name}
    ip46tables -A ${egress-chain name} -o lo -j RETURN
    ip46tables -A ${egress-chain name} -o ${iface} -j RETURN
    ip46tables -A ${egress-chain name} -j REJECT
    ip46tables -D OUTPUT -m owner --uid-owner ${qemu-user name} -j ${egress-chain name} 2>/dev/null || true
    ip46tables -A OUTPUT -m owner --uid-owner ${qemu-user name} -j ${egress-chain name}
  '';
  lift-egress = name: ''
    ip46tables -D OUTPUT -m owner --uid-owner ${qemu-user name} -j ${egress-chain name} 2>/dev/null || true
    ip46tables -F ${egress-chain name} 2>/dev/null || true
    ip46tables -X ${egress-chain name} 2>/dev/null || true
  '';
  restricted-vms = lib.filterAttrs (_: vm: vm.onlyVia != null) vms;
in
{
  flake.modules.nixos.dev-vms =
    { config, pkgs, ... }:
    let
      host = config;
    in
    {
      imports = [ inputs.microvm.nixosModules.host ];

      microvm.vms = lib.mapAttrs (name: vm: {
        # Its own package set, so the nix feature's nixpkgs.config applies
        pkgs = null;
        # Started by dev-vm, not at boot
        autostart = false;
        config = {
          imports = [ self.modules.nixos.dev-guest ] ++ vm.modules;

          networking.hostName = name;

          microvm.interfaces = [
            {
              type = "user";
              id = "vm-${name}";
              inherit (vm) mac;
            }
          ];
          microvm.forwardPorts = [
            {
              from = "host";
              host.address = "127.0.0.1";
              host.port = vm.sshPort;
              guest.port = 22;
            }
          ];

          microvm.credentialFiles = lib.listToAttrs (
            map (
              forge: lib.nameValuePair "git-ro-token.${forge}" host.sops.secrets.${token-secret name forge}.path
            ) vm.forges
          );
          git-ro-tokens = lib.genAttrs vm.forges (forge: "/run/git-ro-token/${forge}");
        };
      }) vms;

      sops.secrets = lib.listToAttrs (
        map (
          { name, forge }:
          lib.nameValuePair (token-secret name forge) (readonly-hosts.${forge}.sopsSecret (qemu-user name))
        ) vm-tokens
      );

      # In kvm, microvm.nix's group, which owns the state directories
      users.users = lib.mapAttrs' (
        name: _:
        lib.nameValuePair (qemu-user name) {
          isSystemUser = true;
          group = "kvm";
        }
      ) vms;

      systemd.services = lib.mapAttrs' (
        name: _:
        lib.nameValuePair "microvm@${name}" {
          overrideStrategy = "asDropin";
          serviceConfig = {
            User = qemu-user name;
            # A fresh store overlay on every start: the VM's Nix database
            # forgets what was built in it after a reboot, so keeping it only
            # piles up orphans. microvm-run recreates it.
            ExecStartPre = "${pkgs.coreutils}/bin/rm -f ${host.microvm.stateDir}/${name}/nix-store.img";
          };
        }
      ) vms;

      networking.firewall.extraCommands = lib.concatStrings (
        lib.mapAttrsToList (name: vm: restrict-egress name vm.onlyVia) restricted-vms
      );
      networking.firewall.extraStopCommands = lib.concatStrings (
        lib.mapAttrsToList (name: _: lift-egress name) restricted-vms
      );

      # dev-vm starts and stops the VMs without sudo
      security.polkit.extraConfig = ''
        polkit.addRule(function (action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              subject.user == "cgeorgii" &&
              /^microvm@(${lib.concatStringsSep "|" (lib.attrNames vms)})\.service$/.test(action.lookup("unit")) &&
              ["start", "stop", "restart"].indexOf(action.lookup("verb")) >= 0) {
            return polkit.Result.YES;
          }
        });
      '';
    };

  flake.modules.homeManager.dev-vms =
    { pkgs, ... }:
    let
      # `dev-vm NAME [FOLDER]`: starts the VM if needed, registers it with hc
      # and opens a herdr space on it, with Claude Code in FOLDER (a path in
      # the VM). How to use them in [file:docs/manual/src/dev-vms.md]
      dev-vm = pkgs.writeShellApplication {
        name = "dev-vm";
        runtimeInputs = [ pkgs.jq ];
        text = ''
          names="${lib.concatStringsSep " " (lib.attrNames vms)}"
          name=''${1:-}
          folder=''${2:-}
          if [[ " $names " != *" $name "* ]]; then
            echo "usage: dev-vm {''${names// /|}} [folder]" >&2
            exit 2
          fi

          # The key is in KeePassXC, so in the agent only while it's unlocked
          if ! ssh-add -L 2>/dev/null | grep -qF "$(cut -d' ' -f2 ${./dev-vm.pub})"; then
            echo "The dev VM key isn't in the agent: unlock KeePassXC" >&2
            exit 1
          fi

          declare -A only_via=(${
            lib.concatStrings (lib.mapAttrsToList (name: vm: "[${name}]=${vm.onlyVia} ") restricted-vms)
          })
          iface=''${only_via[$name]:-}
          if [[ -n $iface ]] && ! ip link show "$iface" &>/dev/null; then
            echo "$iface is down: the $name VM has no network until it's up" >&2
          fi

          if ! systemctl is-active --quiet "microvm@$name"; then
            echo "Starting the $name VM"
            systemctl start "microvm@$name"
          fi

          for _ in $(seq 120); do
            ssh -o BatchMode=yes -o ConnectTimeout=2 "vm-$name" true 2>/dev/null && break
            sleep 1
          done
          ssh -o BatchMode=yes -o ConnectTimeout=2 "vm-$name" true

          if ! hc machine ls --json | jq -e --arg n "$name" '.machines[] | select(.name == $n)' >/dev/null; then
            hc machine add "vm-$name" --name "$name"
          fi

          args=(--machine "$name" --name "$name")
          if [[ -n $folder ]]; then
            args=(--machine "$name" --name "$name: ''${folder##*/}" --folder "$folder" --argv '["claude"]')
          fi
          herdr-app "do" space.new "''${args[@]}"
        '';
      };
    in
    {
      home.packages = [ dev-vm ];
    };
}
