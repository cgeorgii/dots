# Development VMs

Development happens in two VMs on coco, `personal` and `work`, so coding
agents run away from the main account. Each is a herdr machine: a space
opened on it runs its tabs, splits and agents inside the VM. Why and what
they isolate: [ref:1.2-agent-vms]. The VMs are declared in
`modules/system/dev-vms/`.

| VM         | ssh host      | herdr machine | Fetch token for                     |
|------------|---------------|---------------|-------------------------------------|
| `personal` | `vm-personal` | `personal`    | `github.com`                        |
| `work`     | `vm-work`     | `work`        | `gitlab.helmsauer-it-solutions.org` |

## What a VM keeps

- **Kept:** `/home`, a disk image in `/var/lib/microvms/<name>/home.img`. It
  holds the cloned repositories, Claude Code's login and sshd's host keys.
- **Fresh on every start:** everything else, including the writable layer of
  the Nix store. Paths from coco's store are there without a download; what
  the VM builds or downloads itself is gone after a restart.
- **Shared from coco:** only `~/dots`, read-only, so hot-reloaded dotfiles
  work. Edit them on coco.

Nobody in a VM can become root. There is no password and no sudo. The only
way in is ssh with the VM key, which is in KeePassXC.

## Setting up, once

1. Add the key that logs in to the VMs to KeePassXC, following
   [Adding a key](ssh-keys.md#adding-a-key), with two differences:

   - Leave **Require user confirmation when this key is used** unticked.
     herdr reconnects to a VM whenever its connection drops, and every
     `git fetch` from a VM connects again, so a dialog each time would train
     you to click through. The key opens nothing but the VMs.
   - The public key goes into the repository, not `~/.ssh`. ssh picks the
     key from the agent by it, and the VMs authorise it. It stays Ed25519
     until KeePassXC can hold post-quantum keys ([ref:1.8-post-quantum-keys]):

   ```sh
   ssh-keygen -t ed25519 -C dev-vm -N "" -f "$XDG_RUNTIME_DIR/id_dev_vm"
   # attach $XDG_RUNTIME_DIR/id_dev_vm to a KeePassXC entry, then:
   mv "$XDG_RUNTIME_DIR/id_dev_vm.pub" ~/dots/modules/system/dev-vms/dev-vm.pub
   rm "$XDG_RUNTIME_DIR/id_dev_vm"
   ```

2. Rebuild coco. The VMs are installed but don't start.

While KeePassXC is locked the agent has no key, so nothing can connect to a
VM; `dev-vm` says so instead of trying. Unlike other hosts, connecting to a
VM doesn't open KeePassXC's unlock dialog or show a notification.

## Opening a VM

```sh
dev-vm personal                 # a space with a shell in the VM
dev-vm personal ~/code/holo     # a space with Claude Code in that folder
```

`dev-vm` starts the VM if it isn't running, waits for its sshd, registers it
with `hc` the first time, and opens the space. The folder is a path in the
VM, where `~` is the same as on coco.

Stop a VM with `systemctl stop microvm@personal`.

## Network

The `personal` VM reaches the network the way coco does. The `work` VM
reaches it only through the work VPN: bring the tunnel up on coco first
([VPN](vpn.md)). The VPN is a full tunnel, so everything the work VM does,
Claude Code's API calls, Nix downloads and git, goes through it. With the
tunnel down, or Mullvad up instead, coco's firewall rejects the VM's
connections, and `dev-vm work` warns that it has no network. The VM keeps
running; connections work again once the tunnel is back.

DNS isn't covered: the VM asks coco's resolver, which looks names up on
whatever network coco has. Names the VM asks for can leave coco outside the
tunnel, but nothing else can.

To see the rule, run `sudo iptables -L dev-vm-work -v`. Its counters show
what was let out and what was rejected.

## Getting code in

Clone inside the VM, from its shell:

```sh
git clone git@github.com:cgeorgii/holo ~/code/holo
```

The VM fetches over HTTPS with its forge's read-only token, so it can clone
and pull but not push. Put work repositories under `~/code/work/` in the
work VM, so Claude Code uses the work account
([Claude Code accounts](claude.md)).

On first use, run `claude` in the VM and log in. The login is kept with
`/home`.

## Getting commits out

Commits leave a VM only when coco fetches them. In the checkout on coco, add
the VM's copy as a remote once, then fetch, review and push from coco:

```sh
git remote add vm vm-personal:code/holo
git fetch vm
git log -p main..vm/<branch>
```

## Lanes

Lanes are meant to run as herdr tabs in the VM's space, one per worktree,
instead of zellij sessions. holo's `tools/lane` still makes zellij sessions:
that change belongs in the holo repository.

## Starting over

To wipe a VM's home, stop it and delete its image. The next start creates a
fresh one:

```sh
systemctl stop microvm@personal
sudo rm /var/lib/microvms/personal/home.img
ssh-keygen -R '[127.0.0.1]:2201'
```
