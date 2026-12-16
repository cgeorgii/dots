{ self, inputs, ... }:

{
  # The NixOS of every development VM; what differs per VM is in
  # [file:modules/system/dev-vms/dev-vms.nix]. [ref:1.2-agent-vms]
  flake.modules.nixos.dev-guest =
    { lib, pkgs, ... }:
    let
      herdr-pkgs = import inputs.nixpkgs-for-herdr { inherit (pkgs.stdenv.hostPlatform) system; };
    in
    {
      imports = [
        inputs.home-manager.nixosModules.home-manager
      ]
      ++ (with self.modules.nixos; [
        nix
        locale
        zsh
        neovim
        git-ro-tokens
      ]);

      microvm = {
        hypervisor = "qemu";
        vcpu = lib.mkDefault 4;
        mem = lib.mkDefault 12288;

        shares = [
          # Lower layer of the store overlay, so coco's paths need no copy
          {
            proto = "virtiofs";
            tag = "ro-store";
            source = "/nix/store";
            mountPoint = "/nix/.ro-store";
            readOnly = true;
          }
          # Where hot-reloaded dotfiles link to; read-only, so nothing inside
          # can change the configuration
          {
            proto = "virtiofs";
            tag = "dots";
            source = "/home/cgeorgii/dots";
            mountPoint = "/home/cgeorgii/dots";
            readOnly = true;
          }
        ];

        writableStoreOverlay = "/nix/.rw-store";

        # Images in /var/lib/microvms/<name>/, sparse. The store overlay is
        # deleted before every start by dev-vms.
        volumes = [
          {
            image = "home.img";
            mountPoint = "/home";
            size = 64 * 1024;
          }
          {
            image = "nix-store.img";
            mountPoint = "/nix/.rw-store";
            size = 64 * 1024;
          }
        ];
      };

      # QEMU hands systemd credentials (the fetch tokens) over fw_cfg
      boot.initrd.kernelModules = [ "qemu_fw_cfg" ];

      users.mutableUsers = false;
      users.users.cgeorgii = {
        isNormalUser = true;
        # coco's UID, so the files of the ~/dots share are mine here too
        uid = 1000;
        shell = pkgs.zsh;
        hashedPassword = "!";
        openssh.authorizedKeys.keyFiles = [ ./dev-vm.pub ];
      };
      security.sudo.enable = false;
      # Nobody logs in as root, on purpose: cgeorgii by ssh key only
      users.allowNoPasswordLogin = true;

      # /home is a fresh filesystem on first start, and the ~/dots mount
      # creates the home directory as root
      systemd.tmpfiles.rules = [ "d /home/cgeorgii 0700 cgeorgii users -" ];

      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [ "cgeorgii" ];
        };
        # On the persistent volume, so coco's known_hosts stays valid. Hybrid
        # post-quantum, which ssh on coco accepts by default [ref:1.8-post-quantum-keys]
        hostKeys = [
          {
            type = "mldsa44-ed25519";
            path = "/home/.ssh-host-keys/ssh_host_mldsa44_ed25519_key";
          }
        ];
      };

      # The read-only fetch tokens QEMU passed in, for git-ro-tokens, which
      # dev-vms points at /run/git-ro-token/<host>
      systemd.services.git-ro-tokens = {
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ImportCredential = "git-ro-token.*";
        };
        script = ''
          install -d -m 0700 -o cgeorgii -g users /run/git-ro-token
          for f in "$CREDENTIALS_DIRECTORY"/git-ro-token.*; do
            [ -e "$f" ] || continue
            install -m 0400 -o cgeorgii -g users "$f" "/run/git-ro-token/''${f##*/git-ro-token.}"
          done
        '';
      };

      # hc on coco reaches the VM's herdr-core over ssh; the same nixpkgs as
      # coco's keeps the versions in step
      environment.systemPackages = [ herdr-pkgs.herdr-core ];

      home-manager.users.cgeorgii.imports = with self.modules.homeManager; [
        dotfiles
        cgeorgii
        zsh
        starship
        cli
        neovim
        git
        jujutsu
        claude
      ];

      nixpkgs.hostPlatform = "x86_64-linux";

      # Not with a store overlay, which microvm.nix asserts
      nix.settings.auto-optimise-store = lib.mkForce false;

      system.stateVersion = "26.11";
    };
}
