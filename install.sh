#!/bin/sh
set -eu

# TODO(fcasibu): make use of yay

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

# ── Packages ─────────────────────────────────────────────────────────
info "Installing packages from packages/arch.txt..."
sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' packages/arch.txt \
  | xargs -r $SUDO pacman -Syu --needed --noconfirm

for cmd in git stow; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "$cmd is still unavailable after package installation."
    exit 1
  fi
done

ok "Packages installed"

# ── Back up conflicting paths ────────────────────────────────────────
backup_path() {
  target="$1"
  [ -e "$target" ] || [ -L "$target" ] || return 0

  case "$(readlink -f "$target" 2>/dev/null || true)" in
    "$SCRIPT_DIR/home"|"$SCRIPT_DIR/home"/*) return 0 ;;
  esac

  if [ -d "$target" ] && [ ! -L "$target" ]; then
    foreign=0
    while IFS= read -r f; do
      case "$(readlink -f "$f" 2>/dev/null || true)" in
        "$SCRIPT_DIR/home"/*) ;;
        *) foreign=1 ;;
      esac
    done <<EOF
$(find "$target" ! -type d)
EOF
    [ "$foreign" -eq 1 ] || return 0
  fi

  backup="$target.bak.$(date +%Y%m%d%H%M%S)"
  mv "$target" "$backup"
  info "Backed up $target -> $backup"
}

for target in \
  "$HOME/.Xresources" \
  "$HOME/.tmux.conf" \
  "$HOME/.config/alacritty" \
  "$HOME/.config/bat/config" \
  "$HOME/.config/fish/config.fish" \
  "$HOME/.config/fontconfig/fonts.conf" \
  "$HOME/.config/git/config" \
  "$HOME/.config/i3/config" \
  "$HOME/.config/polybar" \
  "$HOME/.config/lazygit" \
  "$HOME/.config/rofi" \
  "$HOME/.config/nvim" \
  "$HOME/.config/starship.toml" \
  "$HOME/.tmux/clipboard.conf" \
  "$HOME/.local/share/wallpapers"
do
  backup_path "$target"
done

# ── Link dotfiles ────────────────────────────────────────────────────
mkdir -p \
  "$HOME/.config/alacritty" \
  "$HOME/.config/bat" \
  "$HOME/.config/fish" \
  "$HOME/.config/fontconfig" \
  "$HOME/.config/git" \
  "$HOME/.config/i3" \
  "$HOME/.config/polybar" \
  "$HOME/.config/lazygit" \
  "$HOME/.config/rofi" \
  "$HOME/.config/nvim" \
  "$HOME/.config/picom" \
  "$HOME/.config/ghostty" \
  "$HOME/.tmux" \
  "$HOME/.local/share"

restow_home() {
  stow "$@" --restow --ignore='^\.zsh(env|rc)$' --dir "$SCRIPT_DIR" --target "$HOME" home
}

info "Checking for stow conflicts..."
if ! stow_out="$(restow_home -n 2>&1)"; then
  err "stow found conflicts. Move or remove the files below, then re-run:"
  printf "%s\n" "$stow_out" >&2
  exit 1
fi

info "Linking dotfiles with stow..."
restow_home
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
  info "Installing Neovim plugins..."
  if ! nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1; then
    warn "Neovim plugin sync failed. Run :Lazy sync inside nvim to retry."
  fi
fi

# ── Optional system latency tuning ───────────────────────────────────
if [ "${INSTALL_SYSTEM_TWEAKS:-0}" = "1" ]; then
  if [ -f system/99-desktop-latency.conf ]; then
    info "Installing system latency tuning..."
    $SUDO install -Dm644 system/99-desktop-latency.conf /etc/sysctl.d/99-desktop-latency.conf
    $SUDO sysctl --system >/dev/null
    ok "System latency tuning installed"
  else
    warn "system/99-desktop-latency.conf not found; skipping."
  fi
fi

# ── Optional Xorg keyboard settings ─────────────────────────────────
if [ "${INSTALL_XORG_KEYBOARD:-0}" = "1" ]; then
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
