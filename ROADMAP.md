# Roadmap

Open work for this configuration. Every ID is registered in [INDEX.md](INDEX.md);
finished and dropped items are in [COMPLETED.md](COMPLETED.md).

## Conventions

**Every item has an ID `<area>.<n>`**, where `<area>` is one of the areas in
[INDEX.md](INDEX.md) and `<n>` is the next free number in that area. The index
is the record of every ID: adding the index row is what creates an ID, so add
it before the item. IDs are identities, not an ordering: they never change and
are never reused, even when an item is dropped. Ordering comes from
`Depends on:` lines.

**Every item heading ends with a tagref tag** named `<id>-<slug>`, the slug
two to four kebab-case words, as on the items below. Cite an item anywhere in the
repository, in Nix comments, scripts, docs or other items, only through a
`ref:` sigil to that tag, never as a bare "2.1"; the index rows do the same.
`tagref check` (a pre-commit hook) rejects refs to missing tags and duplicate
tags, and `tagref list-refs | grep <id>` finds everything that touches an item.

**Fields** sit directly under the heading, one per line, in this order:

- `**Kind:**` `feature` | `bug` | `proposal` | `chore`
- `**Status:**` `open` | `in-progress (<branch or worktree>)` |
  `blocked: <reason>` | `done` | `dropped: <reason>`
- `**Depends on:**` comma-separated refs to other items, or `none`

The body says what and why, and ends with `**Done when:**`, an observable
acceptance bar.

**Finishing or dropping an item** moves it to the top of
[COMPLETED.md](COMPLETED.md) with its final status (`done` or
`dropped: <reason>`), and updates its row in the index. Rewrite the body of a
finished item as a record of what landed; keep `Depends on:` and `Done when:`.

**Untriaged findings go in the Inbox**, as one bullet each, without an ID.
Triaging gives a finding an ID and moves it under its area, or deletes it.

## Inbox

- GTK 4 stays dark in light mode: Home Manager's `gtk4.theme` writes a static
  `~/.config/gtk-4.0/gtk.css` importing `Gruvbox-Dark`, which darkman never swaps.
- systemd-resolved runs after all: `services.mullvad-vpn` enables it, so
  `/etc/resolv.conf` points at `127.0.0.53`, while `modules/system/network.nix`
  says it is deliberately off. Disable it, or fix the comment.

## Items

### 1.1 — Explore an ephemeral root filesystem [tag:1.1-ephemeral-root]

**Kind:** proposal
**Status:** open
**Depends on:** none

Wipe the root filesystem on every boot and keep only state that is declared
to persist, so the machine is exactly what the configuration describes and
undeclared state can't silently pile up. This is an exploration: decide
whether it's worth it, and how, before changing the disk.

- **Current layout:** a single ext4 filesystem on LUKS (`nvme0n1p2`, 1.8 TB,
  671 GB used) holds `/`, `/nix` and `/home`, with swap on a separate LUKS
  partition. Ext4 has no snapshots, so every option below needs a new
  layout, i.e. a reinstall or a careful conversion with a full backup.
- **Ways to wipe root:**
  - a tmpfs mounted at `/`, with `/nix` and a `/persist` on disk; simplest,
    but root lives in RAM;
  - btrfs subvolumes, with root rolled back to an empty snapshot in the
    initrd (with `boot.initrd.systemd`); keeps root on disk and allows
    diffing it before the rollback;
  - ZFS with a blank-snapshot rollback; the same idea, with an
    out-of-tree kernel module.
- **Declaring what persists:** the nix-community `impermanence` module, or
  its newer alternative `preservation`, mounts declared paths from
  `/persist`. Candidates on this machine: `/etc/machine-id`, SSH host keys,
  NetworkManager connections, bluetooth pairings, Mullvad's and fwupd's
  state, `/var/lib/nixos` (UID/GID allocations), and the journal.
- **Home** is a separate decision: wiping it too means listing everything
  else that has to persist (the `~/dots` checkout every out-of-store link
  points into, the KeePassXC database, the tinty state, browser profiles,
  Claude Code's config dirs, ...). Keeping `/home` persistent and wiping
  only root is the usual first step.
- **Inventory first, on the current system:** list what's written outside
  `/nix` and `/home` during normal use, e.g. as root after a few days of
  uptime:
  `find / -xdev \( -path /nix -o -path /home \) -prune -o -newer /run/booted-system -print`
  (`-prune` keeps it out of the store). That list is the persistence set,
  and it shows how big the job is before anything changes.

**Done when:** the inventory exists, a layout and persistence approach is
chosen (or the idea is dropped, with the reason), and if it goes ahead, the
migration is split into its own items.

### 1.2 — Development VMs for coding agents [tag:1.2-agent-vms]

**Kind:** feature
**Status:** in-progress (main)
**Depends on:** none

All development happens in VMs, `personal` and `work`, where coding agents
run without access to the main account, to escalation paths or to
undeclared persistent state. Each VM is a herdr machine, so a space opened
on it runs its tabs, splits and agents inside the VM. The VM setup is a
reusable module, so the clean room ([ref:1.5-clean-room]) can be built on
the same base with its own policy.

- **VMs, not containers:** microvm.nix VMs under QEMU, declared on coco
  (`microvm.vms.<name>`) and run as `microvm@<name>.service`. They don't
  share coco's kernel, unlike the NixOS containers this item first planned.
  Host users were rejected earlier for sharing loopback, `/tmp`, the process
  list and the host's nix-daemon.
- **One per kind of work:** `personal` and `work`, each started on demand,
  not at boot: 31 GB of RAM fits one or two at a time beside the desktop.
  vCPUs and memory are the VM's own, so a runaway agent can't OOM the
  desktop session.
- **Whitelist:** the root filesystem is wiped on every start. What persists
  is `/home` on a disk image under `/var/lib/microvms/<name>/`, which also
  holds sshd's host keys.
- **Code lives in the VM:** repositories are cloned inside, never shared
  from coco, so an agent can't write into a host checkout. Commits leave
  only when coco fetches them over ssh (`git fetch vm-personal`) and pushes
  them after review. No VM holds a credential that can push anywhere.
- **Fetch tokens:** each VM gets only the read-only token of its own forge,
  from [ref:1.6-github-readonly-fetch]: GitHub for `personal`, the work
  GitLab for `work`. sops-nix decrypts it on coco, QEMU passes it in as a
  systemd credential, and git in the VM uses it the same way coco does.
- **Claude Code** logs in once per VM. The login is kept with `/home`.
- **Inside:** one user with coco's UID and a locked password, no wheel, no
  sudo, sshd with only a dedicated key (in KeePassXC, no confirmation), and
  the shared features: zsh, neovim, git, jujutsu, Claude Code and `hc`
  (herdr-core from the same nixpkgs as coco). `~/dots` is shared read-only, so hot-reloaded dotfiles
  resolve, and editing them is not possible from inside.
- **Nix:** the VM reads coco's `/nix/store` through virtiofs as the lower
  layer of an overlay, with its own nix-daemon, so builds and fixed-output
  fetches run in the VM's network. The writable layer is a disk image,
  recreated on every start: microvm.nix's database forgets paths built in it
  after a reboot, so keeping it would only collect orphans.
- **Network:** QEMU user networking. sshd is forwarded to `127.0.0.1` on
  coco only. Each VM's QEMU runs as its own user, `microvm-<name>`, so its
  traffic is that user's sockets on coco. The work VM's may leave only
  through the work VPN's `tun-work` (a full tunnel) and loopback, which
  carries ssh and DNS through coco's resolver; coco's firewall rejects the
  rest, so with the VPN down, or Mullvad up instead, the work VM is offline.
- **Attaching:** `dev-vm <name> [folder]` on coco starts the VM if needed,
  registers it with `hc` and opens a herdr space on it. Lanes are to run as
  herdr tabs there; holo's `tools/lane` still uses zellij.

**Done when:** `dev-vm personal ~/code/holo` opens a herdr space whose
Claude Code runs in the VM; files outside `/home` are gone after a VM
restart; the VM's user can't become root; coco's home is not visible
inside except `~/dots`, read-only; `nix develop` and direnv work inside, with
coco's store paths available without copying; `git fetch` of a private
repository works inside with the VM's own token, and `git fetch vm-personal`
on coco brings commits out; the work VM reaches the internet with the work
VPN up and nothing at all with it down.

### 1.4 — An egress proxy that prompts per host [tag:1.4-egress-prompt-proxy]

**Kind:** feature
**Status:** open
**Depends on:** [ref:1.2-agent-vms]

Network access from the `dev` container is approved per hostname, with a
prompt on the desktop like the one for SSH key use.

- **Since [ref:1.2-agent-vms] moved to VMs:** the plan below assumes a
  container behind a veth link. The VMs use QEMU user networking, but each
  VM's QEMU runs as its own user, so coco's firewall already tells them apart
  by owner: 1.2 uses that to keep the work VM on the VPN. A proxy fits the
  same way: allow a VM's user only to the proxy's port on loopback. Tools
  that ignore `HTTPS_PROXY` then fail, as below.
- **Enforcement:** each container's firewall allows only the proxy's port on
  the host side of its veth link, plus DNS if needed. `HTTPS_PROXY` and
  `HTTP_PROXY` are set inside; tools that ignore them can't connect at all.
  The container's nix-daemon (see [ref:1.2-agent-vms]) is behind the
  same rule.
- **Per hostname, not per IP:** the proxy reads the host from the
  `CONNECT host:port` line, so it needs no TLS interception, and CDN-hosted
  services still get one meaningful prompt.
- **Prompt:** an unknown host opens a zenity dialog naming the container and
  `host:port`, with Deny (the default focus), Allow once and Always. No
  answer within a timeout means deny, so an unattended agent doesn't hang.
- **Allowlists:** one per container, a hot-reloaded file in the repository.
  Always appends to it, so approvals are reviewed in git. `dev`'s is seeded
  with `api.anthropic.com`, `github.com`, `api.github.com`, the GitHub
  download hosts and `cache.nixos.org`.
- **Process:** a small script packaged with its dependencies, run as a
  systemd user service in the desktop session so it can show dialogs.
  OpenSnitch was considered and rejected: it matches traffic by local
  process and IP, and forwarded container traffic has no local process.

**Done when:** a container reaches allowlisted hosts with no prompt; an
unlisted host prompts, and Deny, Allow once, Always and a timeout behave as
described; Always lands in that container's allowlist file; a direct
connection that bypasses the proxy fails.

### 1.5 — A clean room for sensitive data [tag:1.5-clean-room]

**Kind:** feature
**Status:** open
**Depends on:** [ref:1.2-agent-vms]

`acid-helmet` is a container for working on sensitive data on a remote
system reached over a Sophos VPN. Data goes in, and nothing comes out except
over that VPN. It is built on the container module from
[ref:1.2-agent-vms], with the opposite threat model: what matters is
that the data can't leak, to the internet, to the `dev` container or to the
rest of the desktop.

- **No way out:** no outbox, no shared clipboard, no GitHub token, nothing
  bind-mounted writable from the host except the vault below. The only view
  of the data from outside is the attached tmux session.
- **VPN client:** Sophos Connect has no Linux client. The same Sophos
  Firewall VPN is reachable with OpenVPN, using the `.ovpn` profile from the
  Sophos user portal (SSL VPN), or with strongSwan for IPsec. Which one is
  still open: check what the user portal offers. Either way the client runs
  inside the container as container root (with a TUN device,
  `enableTun = true`, for OpenVPN); the agent user can't read its
  credentials. Profile and credentials are sops secrets, passed in the way
  [ref:1.2-agent-vms] passes fetch tokens.
- **One-time password:** the VPN almost certainly requires one, so it can't
  start unattended. `agent acid-helmet` asks for the code, along with the
  vault passphrase, through `systemd-ask-password`, and starts the VPN with
  it.
- **Network:** the only allowed destination is the VPN endpoint. A
  forward-chain rule on the host, on the container's veth, allows its
  IP and port and drops everything else, so container root can't bypass it.
  DNS goes through the tunnel. If the endpoint is a hostname, its IP is
  pinned in the rule. Mullvad on the host blocks or tunnels this traffic,
  so it needs a split-tunnel or firewall exception for the endpoint, or the
  VPN runs inside Mullvad. Later option: run OpenVPN on the host
  (`--ifconfig-noexec --route-noexec`) and move its TUN device into the
  container, so the container has no veth at all.
- **Agent:** undecided. The container is built so Claude Code can be added
  later, but that means allowing `api.anthropic.com` and sending the data
  to Anthropic's API, which has to be acceptable for the data in question.
- **Nix:** the container's own daemon on the overlay store, as in
  [ref:1.2-agent-vms], with no substituter beyond the host's store
  and no network for builds. Tools are built on the host and come in through
  the lower layer.
- **Vault:** the persistent workspace is encrypted separately from the
  disk's LUKS, e.g. a LUKS image under `/persist/agents/acid-helmet/`,
  opened by a system unit the container requires, with the passphrase asked
  through `systemd-ask-password` when `agent acid-helmet` starts it, and
  closed when the container stops. While locked, nothing on the machine can
  read it. While open, host root can, which is unavoidable.
- **Data in:** a read-only inbox bind-mounted from the host. Files are
  moved into the vault from inside.
- **No plaintext on disk:** `MemorySwapMax=0` on the container's unit, so
  the tmpfs root and process memory aren't swapped out.

**Done when:** `agent acid-helmet` asks for the vault passphrase and the VPN
one-time password, opens the vault, connects the VPN from inside and attaches
to tmux; the vault is closed after the container stops; the container can
reach nothing but the VPN endpoint, before and after the tunnel is up; the
inbox is read-only inside and there is no writable path from the container
to the host other than the vault; the `dev` container can't reach it.

### 1.7 — A second laptop, alethiometer [tag:1.7-alethiometer-host]

**Kind:** feature
**Status:** in-progress (main)
**Depends on:** none

`alethiometer`, a Framework Laptop 13 (Ryzen AI 9 HX 370), joins `coco` as
a second host, installed from a USB stick this flake builds.

- **Shared features:** both hosts import the `workstation` module (the
  feature lists, home-manager, the boot loader); coco keeps its X1 Carbon
  module, power tuning and hardware configuration to itself.
- **Disk:** declared with disko: GPT, a 1 GB ESP, and LUKS around btrfs with
  `@root`, `@nix`, `@home`, `@persist` and `@swap` subvolumes, so wiping
  root later ([ref:1.1-ephemeral-root]) needs no repartitioning. Nothing
  is wiped yet.
- **Installer:** `nixosConfigurations.installer`, a minimal ISO carrying the
  flake source and `install-alethiometer`, which partitions, installs from
  the binary cache, makes the machine's sops key and copies the checkout to
  `~/dots`. How to use it: [file:docs/manual/src/installing.md].
- **Hardware:** nixos-hardware's `framework-amd-ai-300-series`, plus a
  hand-written hardware configuration for the first install. The installer
  saves a `nixos-facter` report to `~/dots`, which replaces it.
- **After the first boot:** add the machine's age key to `.sops.yaml`, and
  switch to the facter report.

**Done when:** alethiometer boots from its own disk into the desktop, with
its nixos-hardware module imported and its secrets decrypted at activation.

### 1.8 — Post-quantum keys [tag:1.8-post-quantum-keys]

**Kind:** chore
**Status:** open
**Depends on:** none

Move the keys this configuration uses to hybrid post-quantum algorithms,
following the NSA's December 2026 advisory to speed up the transition. A
hybrid (a post-quantum algorithm with X25519 or Ed25519) stays secure if
either half holds, which matters since the advisory reportedly followed
research on lattice-based schemes, the family ML-KEM and ML-DSA belong to.

Already post-quantum: ssh key exchange (`mlkem768x25519-sha256` is
OpenSSH 10.6's first choice, on coco and in the VMs) and the dev VMs' sshd
host keys (`ssh-mldsa44-ed25519`, [ref:1.2-agent-vms]).

In order of urgency:

- **sops recipients, first:** the repository is public, so the ciphertext of
  every secret is published, and `.sops.yaml` encrypts to three X25519 age
  keys (mine, coco's and alethiometer's). Someone recording them now can
  decrypt them once X25519 falls. Make all three hybrid with `age-keygen -pq`
  (ML-KEM-768 + X25519) and re-encrypt with `sops updatekeys`. sops 3.13.3
  encrypts to and decrypts with `age1pq1…` keys (checked with a throwaway
  key); check that sops-nix's `sops-install-secrets` does too before
  switching the machines' keys.
  Re-encrypting doesn't reach ciphertext already in git history, so rotate
  the secrets themselves afterwards: the read-only GitHub and GitLab tokens
  ([ref:1.6-github-readonly-fetch]) and the work VPN key, which the Sophos
  portal reissues.
- **SSH keys in KeePassXC:** the GitHub key, the gitlab.haskell.org key and
  the dev VM key become `ssh-mldsa44-ed25519`. Blocked on KeePassXC: 2.8.0
  rejects the type, and support is an open pull request,
  [keepassxc#13522](https://github.com/keepassxreboot/keepassxc/pull/13522),
  milestone 2.8.1. Also check that GitHub and gitlab.haskell.org accept the
  type before replacing their keys. Signatures can't be harvested now and
  forged later, so this is less urgent than the secrets.
- **Mullvad:** turn on its quantum-resistant tunnel option for WireGuard,
  declaratively if the module allows it.
- **Work VPN:** its OpenVPN key exchange is the Sophos server's choice. Ask
  work IT whether it supports a post-quantum group.

**Done when:** every file under sops is encrypted only to `age1pq1…`
recipients and the secrets it held before are rotated; both laptops decrypt
them at activation; the ssh keys in KeePassXC are `ssh-mldsa44-ed25519` and
the old ones are removed from GitHub and gitlab.haskell.org; Mullvad's
tunnel is quantum-resistant; the work VPN's answer is recorded here.

### 3.1 — A program to manage roadmap files [tag:3.1-roadmap-program]

**Kind:** feature
**Status:** open
**Depends on:** none

A roadmap like this one (`ROADMAP.md`, `COMPLETED.md`, `INDEX.md`), and ufo's
`roadmap.md`/`COMPLETED.md`, follow conventions that are only enforced by
hand, and keeping the index in step with the items is manual. A small program
over the format keeps them consistent:

- `new <area> <title>`: take the next free ID in the area from the index, add
  its index row and append a skeleton item to `ROADMAP.md`. No number is ever
  claimed by hand.
- `check`: IDs are unique and well formed, every item has all fields in order
  and a `Done when:`, statuses and kinds are valid, areas are declared, and
  every `Depends on:` ID exists. Against the index: every item has exactly
  one row, each row's title and file match the item, open items are in
  `ROADMAP.md` and finished or dropped ones in `COMPLETED.md`, and no row
  points at a missing item. Runs as a pre-commit hook.
- `ready`: open items whose dependencies are all done; the ordering the
  `Depends on:` lines imply, derived on demand.
- `list [--area A] [--status S] [--kind K]`: filtered views, and a count of
  open items per area so an overloaded area shows up.
- `status <id> <status>`: set an item's status, e.g.
  `in-progress (wt/noctalia)`. `done` or `dropped: <reason>` also moves the
  item to the top of `COMPLETED.md` and updates its index row.
- `dot`: the dependency graph for Graphviz.

The format additions this needs (status, kind, areas, inbox, index) are
already the conventions of these files. For ufo, the program also builds the
index ufo doesn't have yet and accepts the existing fractional IDs and tagref
tags, and its `Status:` field replaces the "Part 1 landed / Remaining" prose.
Areas there would be a declared `**Area:**` field, so existing IDs keep their
numbers.

**Done when:** the program runs `new`, `check`, `ready`, `list`, `status` and
`dot` against these files and ufo's roadmap; `check` passes on both (after
fixing what it finds, e.g. ufo's 14 steps without `Depends on:`); and it runs
as a pre-commit hook here.
