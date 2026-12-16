{ self, inputs, ... }:

{
  # What every one of my laptops runs: the features, the user's home and the
  # boot loader. Hosts import it and add their hardware, disks and quirks.
  flake.modules.nixos.workstation = {
    imports = [
      inputs.home-manager.nixosModules.home-manager
    ]
    ++ (with self.modules.nixos; [
      nix
      base
      cgeorgii
      locale
      network
      work
      security
      git
      sops
      input
      peripherals
      fonts
      audio
      oom
      zsh
      tmux
      neovim
      niri
      files
      firefox
      mullvad
    ]);

    home-manager.users.cgeorgii.imports = with self.modules.homeManager; [
      dotfiles
      cgeorgii
      input
      security
      sops
      zsh
      starship
      cli
      btop
      kitty
      tmux
      zellij
      herdr
      neovim
      git
      jujutsu
      claude
      niri
      noctalia
      theme
      files
      firefox
      chat
      spotify
      desktop-apps
      games
    ];

    # Bootloader
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;

    # Steam stuff
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
  };
}
