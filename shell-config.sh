#!/bin/bash
set -e

# Get the directory where the script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# User-local tools such as zoxide and Starship install here. Make the directory
# available before any command checks so existing installs are detected.
LOCAL_BIN="$HOME/.local/bin"
mkdir -p "$LOCAL_BIN"
case ":$PATH:" in
  *":$LOCAL_BIN:"*) ;;
  *) export PATH="$LOCAL_BIN:$PATH" ;;
esac

# --- 0. Check for root user ---
if [[ $EUID -eq 0 ]] && [[ "$1" != "--root" ]]; then
  echo "⚠️  WARNING: You are running this script as root!"
  echo "This will configure zsh for the root user, which is usually not intended."
  echo ""
  echo "If you meant to run this for a regular user, exit and run:"
  echo "  ./zsh-setup.sh"
  echo ""
  echo "If you really want to configure zsh for root, run:"
  echo "  ./zsh-setup.sh --root"
  exit 1
fi

echo "🚀 Starting Zsh setup..."

# --- 1. Install System Packages ---
# Note: We do NOT install fzf or zoxide via apt because Ubuntu repos are often too old
# to support features like "fzf --zsh" or recent zoxide flags.
PACKAGES=(zsh git curl tmux bat btop)

install_packages() {
  if command -v apt >/dev/null 2>&1; then
    sudo apt update && sudo apt install -y "$@"
  elif command -v dnf >/dev/null 2>&1; then
    local pkg
    local -a repo_packages=() upstream_packages=()
    for pkg in "$@"; do
      if [[ "$pkg" == bat || "$pkg" == btop ]] && ! dnf -q list --available "$pkg" >/dev/null; then
        upstream_packages+=("$pkg")
      else
        repo_packages+=("$pkg")
      fi
    done
    if (( ${#upstream_packages[@]} )); then
      repo_packages+=(rpm-build)
    fi
    if (( ${#repo_packages[@]} )); then
      sudo dnf install -y "${repo_packages[@]}"
    fi
    if (( ${#upstream_packages[@]} )); then
      bash "$SCRIPT_DIR/install-release-rpms.sh" "${upstream_packages[@]}"
    fi
  elif command -v yum >/dev/null 2>&1; then
    sudo yum install -y "$@"
  else
    echo "Error: No supported package manager found (apt/dnf/yum)"
    exit 1
  fi
}

# Helper to check if a command exists (handling bat/batcat mapping)
is_missing() {
  if [[ "$1" == "bat" ]]; then
    ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1
  else
    ! command -v "$1" >/dev/null 2>&1
  fi
}

# Check if any package is missing
MISSING_PACKAGES=()
for pkg in "${PACKAGES[@]}"; do
  if is_missing "$pkg"; then
    MISSING_PACKAGES+=("$pkg")
  fi
done

if (( ${#MISSING_PACKAGES[@]} )); then
  echo "📦 Installing missing packages: ${MISSING_PACKAGES[*]}..."
  install_packages "${MISSING_PACKAGES[@]}"
fi

# --- 2. Install Tools (Latest Versions) ---

# Install FZF (Git method ensures latest version for --zsh support)
if [ ! -d "$HOME/.fzf" ]; then
  echo "🔍 Installing FZF (Latest)..."
  git clone --depth 1 https://github.com/junegunn/fzf.git "$HOME/.fzf"
  "$HOME/.fzf/install" --key-bindings --completion --no-update-rc
fi

# Install Zoxide (Official script)
if ! command -v zoxide >/dev/null 2>&1; then
  echo "🚀 Installing Zoxide..."
  curl -sS https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | bash
fi

# --- 3. Install Starship Prompt ---
if ! command -v starship >/dev/null 2>&1; then
  echo "✨ Installing Starship prompt..."
  curl -sS https://starship.rs/install.sh | sh -s -- -y -b "$LOCAL_BIN"
fi

# --- 3. Install Zsh Plugins ---
PLUGIN_DIR="$HOME/.zsh"
mkdir -p "$PLUGIN_DIR"

if [ ! -d "$PLUGIN_DIR/zsh-autosuggestions" ]; then
  echo "📥 Cloning zsh-autosuggestions..."
  git clone https://github.com/zsh-users/zsh-autosuggestions "$PLUGIN_DIR/zsh-autosuggestions"
fi

if [ ! -d "$PLUGIN_DIR/zsh-syntax-highlighting" ]; then
  echo "📥 Cloning zsh-syntax-highlighting..."
  git clone https://github.com/zsh-users/zsh-syntax-highlighting "$PLUGIN_DIR/zsh-syntax-highlighting"
fi

# --- 5. Copy Configuration Files ---
echo "⚙️  Configuring files..."

# Starship Config
mkdir -p ~/.config

if [ -f ~/.config/starship.toml ]; then
  echo "📂 Backing up existing starship.toml to starship.toml.bak..."
  cp ~/.config/starship.toml ~/.config/starship.toml.bak
fi
if [ -f "$SCRIPT_DIR/starship.toml" ]; then
  cp "$SCRIPT_DIR/starship.toml" ~/.config/starship.toml
  echo "✅ Copied starship.toml"
else
  echo "⚠️  Warning: starship.toml not found in $SCRIPT_DIR"
fi

# Zshrc Config
if [ -f ~/.zshrc ]; then
  echo "📂 Backing up existing .zshrc to .zshrc.bak..."
  cp ~/.zshrc ~/.zshrc.bak
fi

if [ -f "$SCRIPT_DIR/.zshrc" ]; then
  cp "$SCRIPT_DIR/.zshrc" ~/.zshrc
  echo "✅ Copied .zshrc"
else
  echo "⚠️  Warning: .zshrc not found in $SCRIPT_DIR"
fi

# Tmux Config
if [ -f ~/.tmux.conf ]; then
  echo "📂 Backing up existing .tmux.conf to .tmux.conf.bak..."
  cp ~/.tmux.conf ~/.tmux.conf.bak
fi

if [ -f "$SCRIPT_DIR/tmux.conf" ]; then
  cp "$SCRIPT_DIR/tmux.conf" ~/.tmux.conf
  echo "✅ Copied .tmux.conf"
else
  echo "⚠️  Warning: tmux.conf not found in $SCRIPT_DIR"
fi

# --- 6. Switch Shell ---
login_user=$(id -un)
zsh_path=$(command -v zsh)
login_shell=${SHELL:-}
if command -v getent >/dev/null; then
  passwd_entry=$(getent passwd "$login_user")
  login_shell=${passwd_entry##*:}
fi

if [[ ! "$login_shell" -ef "$zsh_path" ]]; then
  echo "🔄 Switching default shell to Zsh..."
  if command -v chsh >/dev/null; then
    sudo chsh -s "$zsh_path" "$login_user"
  else
    sudo usermod -s "$zsh_path" "$login_user"
  fi
fi

echo "✔ Setup complete. Logout and SSH back in to see changes!"

