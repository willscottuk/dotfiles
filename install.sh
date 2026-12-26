#!/bin/bash

# Dotfiles and bootstrap installer
# Installs homebrew, core dependencies and chezmoi

set -euo pipefail

trap on_error ERR

e='\033'
RESET="${e}[0m"
BOLD="${e}[1m"
CYAN="${e}[0;96m"
RED="${e}[0;91m"
YELLOW="${e}[0;93m"
GREEN="${e}[0;92m"

_exists() {
  command -v "$1" > /dev/null 2>&1
}

# Success reporter
info() {
  echo -e "${CYAN}${*}${RESET}"
}

# Error reporter
error() {
  echo -e "${RED}${*}${RESET}"
}

# Success reporter
success() {
  echo -e "${GREEN}${*}${RESET}"
}

# End section
finish() {
  success "Done!"
  echo
  sleep 1
}

# Set directory
GITHUB_REPO="willscottuk/dotfiles"
HOMEBREW_INSTALLER_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

on_start() {
  info "           __        __   ____ _  __           "
  info "      ____/ /____   / /_ / __/(_)/ /___   _____"
  info "     / __  // __ \ / __// /_ / // // _ \ / ___/"
  info "  _ / /_/ // /_/ // /_ / __// // //  __/(__  ) "
  info " (_)\__,_/ \____/ \__//_/  /_//_/ \___//____/  "
  info "                                               "
  info "              by @willscottuk                  "
  info "                                               "

  info "👋  This script will setup .dotfiles for you."
  echo "    It will not install anything without your direct agreement!"
  echo
  read -p "    Do you want to proceed with installation? [y/N] " -n 1 answer
  echo
  if [ "${answer}" != "y" ]; then
    exit 1
  fi
}

root_check() {

info "👮‍♂️  Checking user permissions"

if (( $EUID != 0 )); then
    return
else
  # We can't install Homebrew as root; we need to create a user
  if ! _exists brew; then
    read -p "Enter username : " username
    IFS= read -r -s -p "Enter password : " password
    echo
    if id "$username" &>/dev/null; then
      error "user ${username} already exists"
      exit 1
    else
      # Fetch the SSH key first: without it the new user could not log in
      local keys
      keys="$(curl -fsSL "https://raw.githubusercontent.com/${GITHUB_REPO}/main/private_dot_ssh/private_authorized_keys")" \
        || { error "Could not download the SSH key. No user was created."; exit 1; }
      ssh-keygen -l -f - <<< "$keys" > /dev/null \
        || { error "The downloaded SSH key is not valid. No user was created."; exit 1; }

      useradd -m -s /bin/bash "$username"
      printf '%s:%s\n' "$username" "$password" | chpasswd
      # Allow sudo (group is "sudo" on Debian/Ubuntu, "wheel" on Red Hat family)
      if getent group sudo > /dev/null; then
        usermod -aG sudo "$username"
      else
        usermod -aG wheel "$username"
      fi
      success "User has been added to system!"

      # Add ssh keys
      install -d -m 700 -o "$username" -g "$(id -gn "$username")" "/home/$username/.ssh"
      install -m 600 -o "$username" -g "$(id -gn "$username")" /dev/stdin "/home/$username/.ssh/authorized_keys" <<< "$keys"

        IPV4_ADDRESS=$(curl -fsS https://checkip.amazonaws.com || echo "<this server>")
        info "🧑‍💻  Now ssh as the new user, then run this script again"
        echo "    ssh -A ${username}@${IPV4_ADDRESS}"

        exit 0

    fi
  fi
fi


}

install_homebrew() {
  info "🍺  Trying to detect installed Homebrew..."

  if ! _exists brew; then
    echo "    Seems like you don't have Homebrew installed!"
    read -p "    Proceed with Homebrew installation? [y/N] " -n 1 answer
    echo
    if [ "${answer}" != "y" ]; then
      exit 1
    fi

    info "    Installing Homebrew..."
    if _exists apt-get; then
      # https://docs.brew.sh/Homebrew-on-Linux#requirements
      sudo apt-get update
      sudo apt-get install -y build-essential procps curl file git
    fi
    bash -c "$(curl -fsSL ${HOMEBREW_INSTALLER_URL})"
    if [ "$(uname)" = "Darwin" ]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
    else
      eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    fi
  else
    success "⏭️  You already have Homebrew installed. Skipping..."
  fi

  finish
}

install_git() {
  info "Trying to detect installed Git..."

  if ! _exists git; then
    echo "Seems like you don't have Git installed!"
    read -p "Do you agree to proceed with Git installation? [y/N] " -n 1 answer
    echo
    if [ "${answer}" != "y" ]; then
      exit 1
    fi

    info "Installing Git..."

    if [ "$(uname)" = "Darwin" ]; then
      brew install git
    elif [ "$(uname)" = "Linux" ]; then
      sudo apt-get install -y git
    else
      error "Error: Failed to install Git!"
      exit 1
    fi
  else
    success "⏭️  You already have Git installed. Skipping..."
  fi

  finish
}

install_zsh() {
  info "Trying to detect installed Zsh..."

  if ! _exists zsh; then
    echo "Seems like you don't have Zsh installed!"
    read -p "Do you agree to proceed with Zsh installation? [y/N] " -n 1 answer
    echo
    if [ "${answer}" != "y" ]; then
      exit 1
    fi

    info "Installing Zsh..."

    if [ "$(uname)" = "Darwin" ]; then
      brew install zsh zsh-completions
    elif _exists apt-get; then
      # The login shell must not depend on Homebrew: if brew broke, SSH logins would too
      sudo apt-get update
      sudo apt-get install -y zsh
    elif [ "$(uname)" = "Linux" ]; then
      brew install zsh zsh-completions
    else
      error "Error: Failed to install Zsh!"
      exit 1
    fi
  else
    success "⏭️  You already have Zsh installed. Skipping..."
  fi

  if _exists zsh; then
    info "Setting up Zsh as default shell..."

    echo "The script will ask you the password for sudo:"
    echo
    echo "1) When changing your default shell via chsh -s"
    echo

    local zsh_path
    zsh_path="$(command -v zsh)"
    if [ "$(uname)" = "Linux" ] && [ -x /usr/bin/zsh ]; then
      zsh_path=/usr/bin/zsh
    fi
    grep -qxF "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells > /dev/null

    chsh -s "$zsh_path" || error "Error: Cannot set Zsh as default shell!"
  fi

  finish
}

install_software() {
  info "🍻  Installing from Brewfile"

  if ! _exists brew; then
    error "🚨  Error: Brew is not available"
    return
  fi

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  CHEZMOI_SOURCE="${HOME}/.local/share/chezmoi"

  if [ "$(uname)" = "Darwin" ]; then
    BREWFILE_NAME="Brewfile"
  else
    BREWFILE_NAME="Brewfile.linux"
  fi

  BREWFILE="${SCRIPT_DIR}/setup/${BREWFILE_NAME}"
  [ -f "$BREWFILE" ] || BREWFILE="${CHEZMOI_SOURCE}/setup/${BREWFILE_NAME}"

  if [ ! -f "$BREWFILE" ]; then
    error "🚨  Brewfile not found — skipping"
    return
  fi

  brew bundle --file="$BREWFILE"

  finish
}

install_omzsh() {

  if [ ! -f ~/.oh-my-zsh/oh-my-zsh.sh ]; then

    info "💰  Installing oh-my-zsh"

    (yes | sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)")

  fi

  info "⏭️  You already have Oh My Zsh installed. Skipping..."

  finish
}


configure_sudo_ssh() {
  info "🔑  Configuring sudo authentication via SSH agent..."

  # Preserve SSH_AUTH_SOCK when sudoing
  local sudoers_file="/etc/sudoers.d/ssh-auth-sock"
  if [ -f "$sudoers_file" ]; then
    success "⏭️  SSH agent sudo config already exists. Skipping..."
  else
    echo 'Defaults env_keep += "SSH_AUTH_SOCK"' | sudo tee "$sudoers_file" > /dev/null
    sudo chmod 440 "$sudoers_file"
    success "SSH_AUTH_SOCK preserved in sudo environment."
  fi

  # Linux only: install pam_ssh_agent_auth so sudo authenticates via SSH key
  if [ "$(uname)" = "Linux" ]; then
    if dpkg -s libpam-ssh-agent-auth &>/dev/null 2>&1; then
      success "⏭️  libpam-ssh-agent-auth already installed. Skipping..."
    else
      info "    Installing libpam-ssh-agent-auth..."
      sudo apt-get update
      sudo apt-get install -y libpam-ssh-agent-auth
    fi

    local pam_sudo="/etc/pam.d/sudo"
    local pam_line="auth sufficient pam_ssh_agent_auth.so file=%h/.ssh/authorized_keys"
    if grep -qF "pam_ssh_agent_auth" "$pam_sudo"; then
      success "⏭️  PAM sudo already configured. Skipping..."
    else
      # Insert before the first auth or @include line (Ubuntu uses @include common-auth)
      sudo sed -i "0,/^auth\|^@include/s||${pam_line}\n&|" "$pam_sudo"
      success "PAM sudo configured to use SSH agent."
    fi
  fi

  finish
}

install_chezmoi() {

  if ! _exists chezmoi; then

    info "🏡  Installing chezmoi"

    brew install chezmoi

  else
    success "⏭️  You already have Chezmoi installed. Skipping..."
  fi

  if [ -d "$HOME/.local/share/chezmoi/.git" ]; then
    info "🚸  chezmoi already initialized, applying..."
  else
    info "🚀  Initializing chezmoi from ${GITHUB_REPO}..."
    chezmoi init "https://github.com/${GITHUB_REPO}.git"
  fi

  info "📦  Applying dotfiles..."
  chezmoi apply


  finish
}

on_finish() {
  echo
  success "Setup was successfully done!"
  success "Happy Coding!"
  echo
  echo -ne "$RED"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"',------,'"$RESET"
  echo -ne "$YELLOW"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"'|   /\_/\\'"$RESET"
  echo -ne "$GREEN"'-_-_-_-_-_-_-_-_-_-_-_-_-_-'
  echo -e  "$RESET""$BOLD"'~|__( ^ .^)'"$RESET"
  echo -ne "$CYAN"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"'""  ""'"$RESET"
  echo
  info "P.S: Don't forget to restart a terminal :)"
  echo
}

on_error() {
  echo
  error "Wow... Something serious happened!"
  error "Though, I don't know what really happened :("
  error "In case, you want to help me fix this problem, raise an issue -> ${CYAN}https://github.com/${GITHUB_REPO}/issues/new${RESET}"
  echo
  exit 1
}

main() {
  on_start "$*"
  root_check "$*"
  install_homebrew "$*"
  install_git "$*"
  install_zsh "$*"
  install_chezmoi "$*"
  install_software "$*"
  configure_sudo_ssh "$*"
  on_finish "$*"
}

main "$*"