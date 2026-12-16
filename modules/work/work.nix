{ self, ... }:

{
  flake.modules.nixos.work = {
    imports = [
      ./_vpn.nix
      self.modules.nixos.work-ca
    ];
  };

  # The work domain's internal CA, which signs the hosts behind the tunnel.
  # Firefox keeps its own store and installs it through a policy. On its own
  # for the work VM [ref:1.2-agent-vms], which gets no VPN of its own.
  flake.modules.nixos.work-ca = {
    security.pki.certificateFiles = [ ./helmsauer2000-ca.crt ];
  };
}
