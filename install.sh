#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

info() { printf "\033[34m[INFO]\033[0m  %s\n" "$1"; }
ok()   { printf "\033[32m[OK]\033[0m    %s\n" "$1"; }
warn() { printf "\033[33m[WARN]\033[0m  %s\n" "$1" >&2; }
err()  { printf "\033[31m[ERROR]\033[0m %s\n" "$1" >&2; }

USER_NAME="$(id -un)"

if [ ! -f /etc/arch-release ]; then
  err "This installer targets Arch Linux."
  exit 1
fi

if ! command -v pacman >/dev/null 2>&1; then
  err "pacman is required but not found."
  exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
  warn "Running as root: dotfiles will be linked into $HOME, not a regular user's home."
else
  if ! command -v sudo >/dev/null 2>&1; then
    err "sudo is required when not running as root."
    exit 1
  fi
  SUDO="sudo"
fi

if [ ! -f packages/arch.txt ]; then
  err "packages/arch.txt not found."
  exit 1
fi

# ── Check dotfile conflicts ──────────────────────────────────────────
restow_home() {
  stow "$@" --restow --no-folding --dir "$SCRIPT_DIR" --target "$HOME" home
}

check_stow() {
  local output
  if ! output="$(restow_home --simulate 2>&1)"; then
    err "Stow could not link the dotfiles:"
    printf '%s\n' "$output" >&2
    return 1
  fi
}

# Stow may not be installed yet. Inspect the package tree without moving
# anything, and stop at links rather than scanning their destinations.
scan_conflicts() {
  local relative="$1" source target child
  source="$SCRIPT_DIR/home/$relative"
  target="$HOME/$relative"
  if [[ -L "$target" ]]; then
    if [[ "$(readlink -- "$target")" != /* &&
          "$(realpath -e -- "$target" 2>/dev/null)" == "$(realpath -e -- "$source")" ]]; then
      return 0
    fi
  elif [[ ! -e "$target" ]]; then
    return 0
  elif [[ -d "$source" && -d "$target" ]]; then
    for child in "$source"/*; do
      scan_conflicts "$relative/${child##*/}"
    done
    return 0
  fi

  warn "Conflicting path: $target"
  if [[ -d "$target" ]]; then
    manual_conflict=1
  else
    conflicts+=("$relative")
  fi
}

check_conflicts() {
  local source
  conflicts=()
  manual_conflict=0
  shopt -s dotglob nullglob
  for source in "$SCRIPT_DIR/home"/*; do
    scan_conflicts "${source##*/}"
  done
  shopt -u dotglob nullglob

  if (( manual_conflict )); then
    err "Resolve the conflicting directories or directory symlinks before retrying."
    return 1
  fi
  if (( ${#conflicts[@]} )) && [[ "${BACKUP_CONFLICTS:-0}" != 1 ]]; then
    err "Move the conflicting paths or retry with BACKUP_CONFLICTS=1."
    return 1
  fi
}

info "Checking for dotfile conflicts..."
check_conflicts
if (( ${#conflicts[@]} == 0 )) && command -v stow >/dev/null 2>&1; then
  check_stow
fi

# ── Packages ─────────────────────────────────────────────────────────
info "Installing packages from packages/arch.txt (includes a full system upgrade)..."
sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' packages/arch.txt \
  | xargs -r $SUDO pacman -Syu --needed --noconfirm

for cmd in git stow; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "$cmd is still unavailable after package installation."
    exit 1
  fi
done
ok "Packages installed"

# ── Link dotfiles ────────────────────────────────────────────────────
rollback_backups() {
  local relative saved target
  for relative in "${moved[@]}"; do
    saved="$backup_dir/$relative"
    target="$HOME/$relative"
    [[ -e "$saved" || -L "$saved" ]] || continue
    if [[ -e "$target" || -L "$target" ]] || ! mv -T -- "$saved" "$target"; then
      warn "Could not restore $target; the backup is at $saved"
    fi
  done
}

link_dotfiles() (
  check_conflicts
  if (( ${#conflicts[@]} )); then
    backup_dir="$(mktemp -d "$HOME/.dotfiles-backup.XXXXXXXX")"
    moved=()
    trap rollback_backups EXIT
    trap 'exit 1' HUP INT TERM
    info "Backing up conflicting paths under $backup_dir"
    for relative in "${conflicts[@]}"; do
      mkdir -p -- "$(dirname -- "$backup_dir/$relative")"
      moved+=("$relative")
      mv -T -- "$HOME/$relative" "$backup_dir/$relative"
    done
  fi

  check_stow
  info "Linking dotfiles with stow..."
  restow_home
  trap - EXIT
)

link_dotfiles
ok "Dotfiles linked"

# ── tmux plugins ─────────────────────────────────────────────────────
if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  info "Cloning tmux plugin manager..."
  git clone --depth=1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
fi

if [ -x "$HOME/.tmux/plugins/tpm/bin/install_plugins" ]; then
  info "Installing tmux plugins..."
  if ! "$HOME/.tmux/plugins/tpm/bin/install_plugins" >/dev/null 2>&1; then
    warn "tmux plugin install failed. Run prefix + I inside tmux to retry."
  fi
fi

# ── Neovim plugins ───────────────────────────────────────────────────
if command -v nvim >/dev/null 2>&1; then
  info "Restoring Neovim plugins from lazy-lock.json..."
  if ! nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1; then
    warn "Neovim plugin restore failed. Run :Lazy restore inside nvim to retry."
  fi
fi

# ── Optional system tweaks ──────────────────────────────────────────
if [ "${INSTALL_SYSTEM_TWEAKS:-0}" = "1" ]; then
  if [ -f system/99-desktop-latency.conf ]; then
    info "Installing system latency tuning..."
    $SUDO install -Dm644 system/99-desktop-latency.conf /etc/sysctl.d/99-desktop-latency.conf
    $SUDO sysctl --system >/dev/null
    ok "System latency tuning installed"
  else
    warn "system/99-desktop-latency.conf not found; skipping."
  fi

  if [ -f system/90-desktop-keyboard.conf ]; then
    info "Installing Xorg keyboard settings..."
    $SUDO install -Dm644 system/90-desktop-keyboard.conf /etc/X11/xorg.conf.d/90-desktop-keyboard.conf
    ok "Xorg keyboard settings installed; reboot to load them."
  else
    warn "system/90-desktop-keyboard.conf not found; skipping."
  fi
fi

# ── Checks ───────────────────────────────────────────────────────────
current_shell="$(getent passwd "$USER_NAME" | cut -d: -f7 || true)"
if [ "$(id -u)" -ne 0 ] && [ "$current_shell" != /usr/bin/fish ]; then
  warn "Default login shell is not Fish. Run: chsh -s /usr/bin/fish"
fi

echo ""
ok "Installation complete."
echo "  exec /usr/bin/fish -l    # start Fish in this terminal"
