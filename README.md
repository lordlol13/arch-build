# Arch Linux + Hyprland + Quickshell Dotfiles

Reproducible configuration backup and package manifests for this Arch Linux laptop (**Acer Nitro NL16-71G**, Intel i5-13420H + NVIDIA RTX 4050 Mobile, Hyprland 0.56.2 Lua + Quickshell 0.3.2, TokyoNight theme).

## Layout

- `config/` — User desktop configs from `~/.config/` (`hypr`, `quickshell`, `kitty`, `nvim`, `mpv`, `yazi`, `fastfetch`, `obsidian/user-flags.conf`, `gtk-3.0`, `gtk-4.0`)
- `home/` — Shell startup files (`.bashrc`, `.bash_profile`)
- `local-bin/` — Custom helper scripts from `~/.local/bin/` (`notify-send`, `set-video-wallpaper`, `take-screenshot`, `dgpu-run`, `hypr-session-recover`, `apply-arch-overhaul.sh`, `sync-dotfiles`)
- `etc/` — Readable system configuration snapshots from `/etc/` (`mkinitcpio`, `kernel/cmdline`, `modprobe.d`, `sysctl.d`, `udev/rules.d`, `systemd`, `nftables.conf`, `pacman.conf`, `reflector.conf`, `hosts`)
- `packages-repo.txt` — Explicitly installed official Arch repo packages (`pacman -Qqen`)
- `packages-aur.txt` — Explicitly installed AUR / foreign packages (`pacman -Qqem`)

## Keeping This Backup Up to Date

Run the idempotent sync script whenever you tweak configs or install packages:

```bash
sync-dotfiles            # Refresh all snapshots and show git status
sync-dotfiles --commit   # Refresh and auto-commit changes
```

## Applying System-Level Arch Overhaul

System-level changes (`/etc/*`, `pacman`, `mkinitcpio`, `systemd`, NVIDIA D3cold udev rule, firewall, sysctl, fallback `linux-lts` UKI) are staged in an idempotent root script:

```bash
sudo /home/aloha/.local/bin/apply-arch-overhaul.sh
```

After running the system overhaul script, run `sync-dotfiles --commit` to capture the updated `/etc/` configs and package manifests in this repository.
