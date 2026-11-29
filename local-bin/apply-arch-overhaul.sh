#!/usr/bin/env bash
# ==============================================================================
# Arch Linux System Overhaul Script
# Target: Acer Nitro NL16-71G (i5-13420H + NVIDIA RTX 4050 Mobile, 16GB RAM +
#         7.7GiB ZRAM, ext4 root on /dev/nvme0n1p6, 1GiB ESP /boot on
#         /dev/nvme0n1p5, dual-boot with Windows via GRUB 2.16 -> 15_uki -> UKI)
#
# Idempotent: Safe to re-run. Backups of modified /etc files are stored under
#             /var/backups/arch-overhaul-<timestamp>/ before changes are written.
# Ordering:   Live kernel-module operations (NVIDIA udev, nftables, BBR/fq
#             sysctl, hosts, TTY1 autologin, systemd-oomd) run BEFORE
#             `pacman -Syu` so they still have /lib/modules/$(uname -r) even if
#             `pacman -Syu` upgrades the `linux` kernel package.
# Usage:      sudo /home/aloha/.local/bin/apply-arch-overhaul.sh
# ==============================================================================

set -euo pipefail

# --- Logging helpers ----------------------------------------------------------
info() { printf '\n\033[1;34m[INFO]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; exit 1; }

# --- Preflight checks ---------------------------------------------------------
if [[ ${EUID} -ne 0 ]]; then
  die "This script must be run as root. Run: sudo $0"
fi

if ! mountpoint -q /boot; then
  die "/boot is not mounted. Mount the ESP (/dev/nvme0n1p5) at /boot before proceeding."
fi

BACKUP_DIR="/var/backups/arch-overhaul-$(date +%Y%m%d-%H%M%S)"
mkdir -p "${BACKUP_DIR}"
info "Backing up modified system configs to ${BACKUP_DIR}"

backup_file() {
  local src="$1"
  if [[ -f "${src}" ]]; then
    local dest="${BACKUP_DIR}${src}"
    mkdir -p "$(dirname "${dest}")"
    cp -a "${src}" "${dest}"
  fi
}

RUNNING_MODULES_EXIST=true
if [[ ! -d "/lib/modules/$(uname -r)" ]]; then
  RUNNING_MODULES_EXIST=false
  warn "/lib/modules/$(uname -r) is missing (kernel was upgraded without reboot). Configs will be written and enabled, but live module loading requires a reboot."
fi

# ==============================================================================
# 1. Fix NVIDIA RTX 4050 D3cold Runtime PM & Power Services
# ==============================================================================
info "1/4: Configuring NVIDIA RTX 4050 D3cold runtime PM udev rules and services..."

# /etc/modprobe.d/nvidia.conf sets S0ix, PreserveVideoMemoryAllocations, DynamicPowerManagement=0x02,
# plus NVreg_GpuInitOnProbe=1 (required on NVIDIA 620+ where GpuInitOnProbe=2 defers GSP init and leaves GPU in D0).
backup_file /etc/modprobe.d/nvidia.conf
cat <<'EOF' > /etc/modprobe.d/nvidia.conf
options nvidia_drm modeset=1 fbdev=0
options nvidia NVreg_EnableS0ixPowerManagement=1 NVreg_PreserveVideoMemoryAllocations=1 NVreg_DynamicPowerManagement=0x02 NVreg_GpuInitOnProbe=1
EOF
chmod 0644 /etc/modprobe.d/nvidia.conf

# Add udev rule so 0000:01:00.0 (VGA) and sibling NVIDIA PCI functions switch
# power/control from "on" to "auto" both at boot (add/bind) and live (change).
backup_file /etc/udev/rules.d/80-nvidia-pm.rules
cat <<'EOF' > /etc/udev/rules.d/80-nvidia-pm.rules
# Enable runtime PM (D3cold) for NVIDIA PCI devices (vendor 0x10de)
# VGA (0x030000), 3D (0x030200), Audio (0x040300), USB xHCI (0x0c0330), USB-C UCSI (0x0c8000)
ACTION=="add|change|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="add|change|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="add|change|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x040300", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="add|change|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x0c0330", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="add|change|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x0c8000", TEST=="power/control", ATTR{power/control}="auto"

# Restore power/control to "on" when NVIDIA GPU driver unbinds
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="on"
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="on"
EOF
chmod 0644 /etc/udev/rules.d/80-nvidia-pm.rules

# Embed i915 in MODULES and both NVIDIA PM + I2C touchpad udev rules in initramfs FILES
backup_file /etc/mkinitcpio.conf
sed -i -E 's|^MODULES=\(.*\)|MODULES=(i915)|' /etc/mkinitcpio.conf
sed -i -E 's|^FILES=\(.*\)|FILES=(/etc/udev/rules.d/80-nvidia-pm.rules /etc/udev/rules.d/90-touchpad-i2c-power.rules)|' /etc/mkinitcpio.conf

# Disable Intel i915 PSR on Raptor Lake-P eDP 180Hz to prevent display freezes & page-flip EINVAL
backup_file /etc/modprobe.d/i915.conf
cat <<'EOF' > /etc/modprobe.d/i915.conf
options i915 enable_psr=0
EOF
chmod 0644 /etc/modprobe.d/i915.conf

# Blacklist iTCO_wdt to eliminate reboot watchdog0 warnings and overhead
backup_file /etc/modprobe.d/blacklist-watchdog.conf
cat <<'EOF' > /etc/modprobe.d/blacklist-watchdog.conf
blacklist iTCO_wdt
blacklist iTCO_vendor_support
EOF
chmod 0644 /etc/modprobe.d/blacklist-watchdog.conf

udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=pci --attr-match=vendor=0x10de
udevadm settle
# Initialize GSP if NVreg_GpuInitOnProbe=2 deferred probe on current boot, allowing immediate D3cold transition
nvidia-smi >/dev/null 2>&1 || true
ok "Reloaded udev rules, initialized GSP, and triggered NVIDIA PCI runtime PM."

# Disable nvidia-hibernate/suspend/resume services:
# - ZRAM-only swap cannot hibernate
# - NVIDIA 615+ has UseKernelSuspendNotifiers=1 enabled by default (/proc/driver/nvidia/suspend does not exist)
systemctl disable nvidia-hibernate.service nvidia-suspend.service nvidia-resume.service 2>/dev/null || true
ok "Disabled legacy nvidia-{hibernate,suspend,resume}.service (kernel suspend notifiers active)."

# Ensure Acer Nitro lid state ('open'), PS/2 keyboard wake ('enabled'), and Intel LPSS I2C touchpad controller power ('on')
# are configured at boot and re-asserted after every s2idle suspend resume.
cat <<'EOF' > /etc/tmpfiles.d/acpi-lid-fix.conf
# Force ACPI lid state to 'open', keep I2C touchpad controller awake, and enable PS/2 keyboard wake
w /sys/module/button/parameters/lid_init_state - - - - open
w /sys/bus/pci/devices/0000:00:15.0/power/control - - - - on
w /sys/bus/platform/devices/i2c_designware.2/power/control - - - - on
w /sys/devices/platform/i8042/serio0/power/wakeup - - - - enabled
EOF
chmod 0644 /etc/tmpfiles.d/acpi-lid-fix.conf

cat <<'EOF' > /etc/systemd/system/acer-nitro-resume.service
[Unit]
Description=Restore Acer Nitro NL16-71G ACPI lid state, keyboard wake, and I2C touchpad power after suspend
After=suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target

[Service]
Type=oneshot
ExecStart=/usr/bin/sh -c 'echo open > /sys/module/button/parameters/lid_init_state 2>/dev/null || true; echo on > /sys/bus/pci/devices/0000:00:15.0/power/control 2>/dev/null || true; echo on > /sys/bus/platform/devices/i2c_designware.2/power/control 2>/dev/null || true; echo enabled > /sys/devices/platform/i8042/serio0/power/wakeup 2>/dev/null || true'

[Install]
WantedBy=suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
EOF
chmod 0644 /etc/systemd/system/acer-nitro-resume.service
systemctl daemon-reload
systemctl enable acer-nitro-resume.service
ok "Installed and enabled acer-nitro-resume.service for post-s2idle wake recovery."

# ==============================================================================
# 2. Security, Firewall, Sysctl, Hosts, Autologin & OOMD Hardening
#    (Applied BEFORE pacman -Syu so nf_tables, sch_fq, tcp_bbr load live!)
# ==============================================================================
info "2/4: Hardening nftables, sysctl, /etc/hosts, TTY1 autologin, and systemd-oomd..."

# Harden /etc/nftables.conf (drop inbound SSH since sshd.service is disabled)
backup_file /etc/nftables.conf
NFT_TMP="$(mktemp)"
trap 'rm -f "${NFT_TMP:-}" "${CMDLINE_TMP:-}"' EXIT
cat <<'EOF' > "${NFT_TMP}"
#!/usr/bin/nft -f
# vim:set ts=2 sw=2 et:

# IPv4/IPv6 Simple & Safe firewall ruleset (workstation/laptop, no inbound SSH).
destroy table inet filter
table inet filter {
  chain input {
    type filter hook input priority filter
    policy drop

    ct state invalid drop comment "early drop of invalid connections"
    ct state {established, related} accept comment "allow tracked connections"
    iif lo accept comment "allow from loopback"
    meta l4proto { icmp, icmpv6 } accept comment "allow icmp"
    pkttype host limit rate 5/second counter reject with icmpx type admin-prohibited
    counter
  }
  chain forward {
    type filter hook forward priority filter
    policy drop
  }
}
EOF
if [[ "${RUNNING_MODULES_EXIST}" == true ]]; then
  nft -c -f "${NFT_TMP}" || die "nftables syntax check failed!"
fi
install -m 0644 "${NFT_TMP}" /etc/nftables.conf
rm -f "${NFT_TMP}"
systemctl enable nftables.service
if [[ "${RUNNING_MODULES_EXIST}" == true ]]; then
  systemctl start nftables.service
  ok "Validated, installed, and activated /etc/nftables.conf."
else
  warn "Installed and enabled nftables.service; will activate on next boot."
fi

# Ensure sch_fq and tcp_bbr modules load at early boot before systemd-sysctl
mkdir -p /etc/modules-load.d
cat <<'EOF' > /etc/modules-load.d/net-bbr.conf
sch_fq
tcp_bbr
EOF
chmod 0644 /etc/modules-load.d/net-bbr.conf
if [[ "${RUNNING_MODULES_EXIST}" == true ]]; then
  modprobe sch_fq
  modprobe tcp_bbr
fi

# Update /etc/sysctl.d/99-laptop-optimize.conf (ZRAM & memory responsiveness + min_free_kbytes + NMI + BBR)
backup_file /etc/sysctl.d/99-laptop-optimize.conf
cat <<'EOF' > /etc/sysctl.d/99-laptop-optimize.conf
# ZRAM & memory responsiveness optimizations
vm.swappiness = 150
vm.min_free_kbytes = 131072
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
vm.dirty_ratio = 15
vm.dirty_background_ratio = 5

# Disable NMI watchdog for deeper CPU package C-states during s2idle
kernel.nmi_watchdog = 0

# Kernel & network hardening + BBR congestion control
kernel.kptr_restrict = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF
chmod 0644 /etc/sysctl.d/99-laptop-optimize.conf
if [[ "${RUNNING_MODULES_EXIST}" == true ]]; then
  sysctl --system >/dev/null
  ok "Applied /etc/sysctl.d/99-laptop-optimize.conf (including min_free_kbytes, BBR & rp_filter)."
else
  sysctl --system >/dev/null || warn "Some sysctl keys (e.g., BBR/fq) require reboot to load modules."
fi

# Apply THP=madvise live immediately and configure ZRAM = ram for next boot
if [[ -w /sys/kernel/mm/transparent_hugepage/enabled ]]; then
  echo madvise > /sys/kernel/mm/transparent_hugepage/enabled
  ok "Set live transparent_hugepage to madvise."
fi

backup_file /etc/systemd/zram-generator.conf
cat <<'EOF' > /etc/systemd/zram-generator.conf
[zram0]
zram-size = ram
compression-algorithm = zstd
swap-priority = 100
EOF
chmod 0644 /etc/systemd/zram-generator.conf

# Configure wireless regulatory domain (UZ) and apply live
if [[ -f /etc/conf.d/wireless-regdom ]]; then
  backup_file /etc/conf.d/wireless-regdom
fi
mkdir -p /etc/conf.d
cat <<'EOF' > /etc/conf.d/wireless-regdom
WIRELESS_REGDOM="UZ"
EOF
chmod 0644 /etc/conf.d/wireless-regdom
if [[ -x /usr/bin/set-wireless-regdom ]]; then
  /usr/bin/set-wireless-regdom || warn "set-wireless-regdom returned non-zero."
  ok "Configured WIRELESS_REGDOM=\"UZ\"."
fi

# Fix /etc/hosts to map local hostname 'muzaffar'
backup_file /etc/hosts
if ! grep -qE '^127\.0\.1\.1[[:space:]]+muzaffar([[:space:]]|$)' /etc/hosts; then
  printf '127.0.1.1        muzaffar\n' >> /etc/hosts
fi
ok "Ensured '127.0.1.1 muzaffar' exists in /etc/hosts."

# Ensure TTY1 autologin is enabled so Hyprland starts immediately on power-on via ~/.bash_profile
AUTOLOGIN_CONF="/etc/systemd/system/getty@tty1.service.d/autologin.conf"
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat <<'EOF' > "${AUTOLOGIN_CONF}"
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin aloha %I $TERM
EOF
chmod 0644 "${AUTOLOGIN_CONF}"
systemctl daemon-reload
ok "Configured TTY1 autologin drop-in for instant Hyprland startup and reloaded systemd."

# Enable systemd-oomd.service with user-.slice pressure protection (kills runaway hogs before freeze)
mkdir -p /etc/systemd/oomd.conf.d /etc/systemd/system/user-.slice.d
backup_file /etc/systemd/oomd.conf.d/10-desktop.conf
cat <<'EOF' > /etc/systemd/oomd.conf.d/10-desktop.conf
[OOM]
DefaultMemoryPressureDurationSec=20s
EOF
chmod 0644 /etc/systemd/oomd.conf.d/10-desktop.conf

backup_file /etc/systemd/system/user-.slice.d/50-oomd.conf
cat <<'EOF' > /etc/systemd/system/user-.slice.d/50-oomd.conf
[Slice]
ManagedOOMMemoryPressure=kill
ManagedOOMMemoryPressureLimit=80%
EOF
chmod 0644 /etc/systemd/system/user-.slice.d/50-oomd.conf
systemctl daemon-reload

if [[ -e /proc/pressure/memory ]]; then
  systemctl enable systemd-oomd.service
  systemctl restart systemd-oomd.service
  ok "Enabled and restarted systemd-oomd.service with user-.slice pressure kill policy."
else
  warn "/proc/pressure/memory not found; skipping systemd-oomd.service."
fi

# ==============================================================================
# 3. Update /etc/kernel/cmdline & Rebuild Active Linux UKI Immediately
#    (Runs BEFORE pacman -Syu so Acer Nitro s2idle/lid flags are
#     embedded in the UKI even if package downloads are interrupted)
# ==============================================================================
info "3/5: Updating /etc/kernel/cmdline with Acer Nitro flags and rebuilding active Linux UKI..."

EXPECTED_ROOT="root=PARTUUID=e40d2f19-aab5-4558-a616-57fa2aaa0c3d"
if [[ ! -f /etc/kernel/cmdline ]] || ! grep -q "${EXPECTED_ROOT}" /etc/kernel/cmdline; then
  die "Safety abort: /etc/kernel/cmdline does not contain expected ${EXPECTED_ROOT}. Refusing to overwrite."
fi

backup_file /etc/kernel/cmdline
cat <<'EOF' > /etc/kernel/cmdline
root=PARTUUID=e40d2f19-aab5-4558-a616-57fa2aaa0c3d zswap.enabled=0 rw rootfstype=ext4 loglevel=3 quiet button.lid_init_state=open transparent_hugepage=madvise
EOF
chmod 0644 /etc/kernel/cmdline
ok "Updated /etc/kernel/cmdline with root/zswap + button.lid_init_state=open + transparent_hugepage=madvise."

# Disable hibernate/hybrid-sleep/suspend-then-hibernate on ZRAM-only swap
mkdir -p /etc/systemd/sleep.conf.d
cat <<'EOF' > /etc/systemd/sleep.conf.d/10-zram-no-hibernate.conf
[Sleep]
AllowHibernation=no
AllowHybridSleep=no
AllowSuspendThenHibernate=no
EOF
chmod 0644 /etc/systemd/sleep.conf.d/10-zram-no-hibernate.conf

# Sanitize /etc/default/grub (remove stale i8042.* flags) and fix /etc/bluetooth mode
if [[ -f /etc/default/grub ]]; then
  backup_file /etc/default/grub
  sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet button.lid_init_state=open transparent_hugepage=madvise"|' /etc/default/grub
fi
if [[ -d /etc/bluetooth ]]; then
  chmod 0755 /etc/bluetooth
fi

# Configure linux-lts.preset for both default and fallback UKIs (recovery resilience)
backup_file /etc/mkinitcpio.d/linux-lts.preset
cat <<'EOF' > /etc/mkinitcpio.d/linux-lts.preset
# mkinitcpio preset file for the 'linux-lts' package

#ALL_config="/etc/mkinitcpio.conf"
ALL_kver="/boot/vmlinuz-linux-lts"

PRESETS=('default' 'fallback')

#default_config="/etc/mkinitcpio.conf"
default_uki="/boot/EFI/Linux/arch-linux-lts.efi"
default_options="--splash /usr/share/systemd/bootctl/splash-arch.bmp"

#fallback_config="/etc/mkinitcpio.conf"
fallback_uki="/boot/EFI/Linux/arch-linux-lts-fallback.efi"
fallback_options="-S autodetect"
EOF
chmod 0644 /etc/mkinitcpio.d/linux-lts.preset

mkdir -p /boot/EFI/Linux
rm -f /boot/initramfs-linux-lts.img /boot/initramfs-linux-lts-fallback.img \
      /boot/EFI/Linux/arch-linux.efi /boot/EFI/Linux/arch-linux-fallback.efi
if [[ "${RUNNING_MODULES_EXIST}" == true ]] && [[ -f /boot/vmlinuz-linux-lts ]]; then
  mkinitcpio -p linux-lts
  ok "Rebuilt default and fallback arch-linux-lts UKIs."
fi

# ==============================================================================
# 4. Fix Active Partial Upgrade & Package Hygiene
# ==============================================================================
info "4/4: Ensuring system packages and hygiene tools are installed..."

# Remove stale pacman db.lck if no pacman process is running
if [[ -f /var/lib/pacman/db.lck ]] && ! pgrep -x pacman >/dev/null 2>&1; then
  warn "Removing stale /var/lib/pacman/db.lck (no running pacman process)."
  rm -f /var/lib/pacman/db.lck
fi

# Swap nvidia-open-dkms -> precompiled nvidia-open-lts so kernel updates skip slow DKMS builds
if pacman -Q nvidia-open-dkms >/dev/null 2>&1 && ! pacman -Q nvidia-open-lts >/dev/null 2>&1; then
  info "Replacing nvidia-open-dkms with precompiled nvidia-open-lts..."
  pacman -Rdd --noconfirm nvidia-open-dkms
fi

pacman -Syu --needed --noconfirm \
  linux-lts \
  linux-lts-headers \
  nvidia-open-lts \
  wireless-regdb \
  thermald \
  python-gobject \
  pacman-contrib \
  papirus-icon-theme \
  jq \
  uv \
  btop \
  arch-audit \
  fwupd \
  rsync \
  restic

ok "Stabilization packages, audit/backup tools (arch-audit, fwupd, rsync, restic), and CLI tools installed."

ORPHANS="$(pacman -Qdtq || true)"
if [[ -n "${ORPHANS}" ]]; then
  info "Removing orphaned packages: ${ORPHANS//$'\n'/ }"
  # shellcheck disable=SC2086
  pacman -Rns --noconfirm ${ORPHANS}
  ok "Removed orphaned packages."
else
  ok "No orphaned packages to remove."
fi

systemctl enable --now thermald.service
systemctl enable NetworkManager-dispatcher.service

# Enable periodic pacman cache pruning (keeps 3 versions instead of wiping cache)
systemctl enable --now paccache.timer
ok "Enabled paccache.timer."

# Tune /etc/pacman.conf for parallel downloads and readable upgrade tables
backup_file /etc/pacman.conf
sed -i 's|^#VerbosePkgLists|VerbosePkgLists|' /etc/pacman.conf
sed -i 's|^#\?ParallelDownloads.*|ParallelDownloads = 10|' /etc/pacman.conf
ok "Configured VerbosePkgLists and ParallelDownloads = 10 in /etc/pacman.conf."

# Tune /etc/makepkg.conf for parallel builds and multi-threaded fast zstd compression
backup_file /etc/makepkg.conf
if grep -qE '^#?MAKEFLAGS=' /etc/makepkg.conf; then
  sed -i 's|^#\?MAKEFLAGS=.*|MAKEFLAGS="-j$(nproc)"|' /etc/makepkg.conf
else
  printf '\nMAKEFLAGS="-j$(nproc)"\n' >> /etc/makepkg.conf
fi
if grep -qE '^#?COMPRESSZST=' /etc/makepkg.conf; then
  sed -i 's|^#\?COMPRESSZST=.*|COMPRESSZST=(zstd -c -T0 --fast -)|' /etc/makepkg.conf
else
  printf 'COMPRESSZST=(zstd -c -T0 --fast -)\n' >> /etc/makepkg.conf
fi
ok "Configured MAKEFLAGS=\"-j\$(nproc)\" and multi-threaded COMPRESSZST in /etc/makepkg.conf."

# Configure reflector and enable weekly mirror refresh timer
backup_file /etc/xdg/reflector/reflector.conf
mkdir -p /etc/xdg/reflector
cat <<'EOF' > /etc/xdg/reflector/reflector.conf
# Reflector configuration file for the systemd service.
# See "reflector --help" for details.

--save /etc/pacman.d/mirrorlist
--protocol https
--latest 10
--sort rate
EOF
chmod 0644 /etc/xdg/reflector/reflector.conf
systemctl enable --now reflector.timer
ok "Configured /etc/xdg/reflector/reflector.conf and enabled reflector.timer."

# Verify both default and fallback UKIs exist and are non-empty
[[ -s /boot/EFI/Linux/arch-linux-lts.efi ]] || die "Expected UKI missing or empty: /boot/EFI/Linux/arch-linux-lts.efi"
[[ -s /boot/EFI/Linux/arch-linux-lts-fallback.efi ]] || die "Expected fallback UKI missing or empty: /boot/EFI/Linux/arch-linux-lts-fallback.efi"
ok "Verified /boot/EFI/Linux/arch-linux-lts.efi and fallback UKI."

# ==============================================================================
# 5. Post-Apply Verification Report
# ==============================================================================
info "Running post-apply verification checks..."

echo "--- Package Versions (mesa & vulkan-intel should match) ---"
pacman -Q mesa vulkan-intel vulkan-mesa-implicit-layers pacman-contrib jq \
  linux-lts linux-lts-headers nvidia-open-lts uv btop grub

echo "--- makepkg.conf & reflector.conf ---"
grep -nE '^(MAKEFLAGS|COMPRESSZST)=' /etc/makepkg.conf
cat /etc/xdg/reflector/reflector.conf

echo "--- NVIDIA RTX 4050 Runtime PM (waiting 3s for D3cold transition) ---"
sleep 3
for dev in /sys/bus/pci/devices/0000:01:00.*; do
  [[ -d "${dev}" ]] || continue
  printf '%s: class=%s control=%s status=%s suspended_ms=%s\n' \
    "$(basename "${dev}")" \
    "$(cat "${dev}/class")" \
    "$(cat "${dev}/power/control")" \
    "$(cat "${dev}/power/runtime_status")" \
    "$(cat "${dev}/power/runtime_suspended_time")"
done
if [[ -r /sys/class/power_supply/BAT0/power_now ]]; then
  awk '{printf "BAT0 power_now: %.2f W\n", $1/1000000}' /sys/class/power_supply/BAT0/power_now
fi

echo "--- Boot / UKI Status ---"
printf '/etc/kernel/cmdline: %s\n' "$(cat /etc/kernel/cmdline)"
ls -lh /boot/EFI/Linux/
df -h /boot
if command -v objcopy >/dev/null 2>&1; then
  CMDLINE_TMP="$(mktemp)"
  if objcopy -O binary --only-section=.cmdline /boot/EFI/Linux/arch-linux-lts.efi "${CMDLINE_TMP}" 2>/dev/null; then
    printf 'Embedded arch-linux-lts.efi .cmdline: %s\n' "$(tr -d '\0' < "${CMDLINE_TMP}")"
  fi
  rm -f "${CMDLINE_TMP}"
fi

echo "--- Active nftables Ruleset ---"
nft list ruleset || warn "nftables ruleset will activate after reboot."

echo "--- Active Sysctl Values ---"
sysctl \
  kernel.kptr_restrict \
  net.ipv4.conf.all.rp_filter \
  net.ipv4.conf.default.rp_filter \
  net.ipv4.conf.all.accept_redirects \
  net.ipv4.conf.all.send_redirects \
  net.core.default_qdisc \
  net.ipv4.tcp_congestion_control

echo "--- /etc/hosts & TTY1 Autologin ---"
cat /etc/hosts
if [[ -s "${AUTOLOGIN_CONF}" ]]; then
  ok "TTY1 autologin drop-in is active: ${AUTOLOGIN_CONF}"
else
  warn "Autologin file missing: ${AUTOLOGIN_CONF}"
fi

echo "--- Systemd Unit States ---"
for unit in \
  paccache.timer \
  reflector.timer \
  acer-nitro-resume.service \
  nvidia-hibernate.service \
  nvidia-suspend.service \
  nvidia-resume.service \
  nftables.service \
  systemd-oomd.service; do
  printf '%-28s enabled=%-10s active=%s\n' \
    "${unit}" \
    "$(systemctl is-enabled "${unit}" 2>/dev/null || true)" \
    "$(systemctl is-active "${unit}" 2>/dev/null || true)"
done

printf '\n\033[1;32m[DONE]\033[0m Arch overhaul applied successfully. Backups saved to: %s\n' "${BACKUP_DIR}"
printf 'Reboot when convenient to boot the updated UKI (with Acer Nitro kernel flags) and upgraded Mesa/kernel stack.\n'
