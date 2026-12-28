#!/bin/bash
#
# Functions used to setup the environment and orchestrate configuration of rice components.

#######
# Configure /etc/pacman.conf, enabling features like parallel downloads and the ILoveCandy easter egg.
#
# Requires:
#   Active sudo privileges. The caller must ensure the user is already authenticated
#   (e.g., by running `sudo -v` beforehand) as this function does not prompt for a password.
#
# Returns:
#   1 - If sudo privileges are missing/expired.
#######
setup_pacman_conf() {
  if ! sudo -n true 2>/dev/null; then
    error "Sudo privileges missing or expired. Cannot configure pacman.conf."
    return 1
  fi

  printf "%s\n" "Optmizing pacman.conf..."
  # Adds the ILoveCandy easter egg (ASCII Pacman)
  if ! grep -q "ILoveCandy" /etc/pacman.conf; then
    sudo sed -i '/^Color/a ILoveCandy' /etc/pacman.conf
  fi

  sudo sed -i 's/^#Color/Color/' /etc/pacman.conf
  sudo sed -i 's/^#ParallelDownloads = 5/ParallelDownloads = 10/' /etc/pacman.conf
  # Multilib repository is required for 32-bit packages
  sudo sed -i '/^#\[multilib\]/,/^#Include = \/etc\/pacman.d\/mirrorlist/ s/^#//' /etc/pacman.conf

  sudo pacman -Sy
}

#######
# Backups the specified directory or file to the location specified in the $BACKUP_DIR global variable.
#
# Creates $BACKUP_DIR if it doesn't exists.
#
# Arguments:
#   $1 - The directory/file to backup
#######
backup_dir() {
  if ! [ -d "$BACKUP_DIR" ]; then
    dry_run mkdir -p "$BACKUP_DIR"
  fi

  if [ -e "$1" ]; then
    dry_run mv "$1" "$BACKUP_DIR"
  else
    dry_run error "Fail to backup '$1'. It doesn't exists. Skipping..."
  fi
}

#######
# Configures the '.zshenv' file.
#
# Creates the '~/.zshenv' file if it doesn't exist.
# Symlinks the repo's '.zshenv' as '~/.zshenv_rice', and if it isn't being
# sourced by the user's file, injects the source command.
#
# Globals:
#   DOTFILES_PATH
#
# Arguments:
#   None
#######
zsh_pre_config() {
  local SOURCE="$DOTFILES_PATH/.zshenv"
  local TARGET="$HOME/.zshenv"

  dry_run touch "$TARGET"

  append_to_zshenv() {
    {
      printf "\n\n"
      printf "%s\n" "# Put your personal env vars in ~/.zshenv" \
        "# This sourced file is intended to store commom env vars, like XDG_* and ZDOTDIR" \
        "source $HOME/.zshenv_rice"
    } >>"$TARGET"
  }

  if [ -f "$SOURCE" ]; then
    dry_run ln -snf "$SOURCE" "$HOME/.zshenv_rice"

    if ! grep -q "source $HOME/.zshenv_rice" "$TARGET"; then
      dry_run append_to_zshenv
    fi
  else
    dry_run warn "The '.zshenv' file doesn't exist in the dotfiles root. Unable to source it." \
      "The setup will proceed, but the Zsh configs will fail if the env vars defined in that file don't exist."
  fi
}

download_yazi_packages() {
  dry_run info "Downloading Yazi packages..."

  if command -v ya &>/dev/null; then
    dry_run ya pkg install
  else
    dry_run info "Ya package manager not available." "Proceeding without the downloads."
  fi
}

#######
# Symlinks each directory in the repo's own .config/ to user's ~/.config/
#
# Relies on backup_dir function to make the backup before perform the symlinking.
#######
symlink_config_dirs() {
  dry_run printf "\n%s\n" "Symlinking configuration directories..."

  if ! [ -d "$HOME/.config" ]; then
    dry_run mkdir -p "$HOME/.config"
  fi

  for dir in "${!CONFIG_DIRS[@]}"; do
    if [ "${CONFIG_DIRS[$dir]}" = false ]; then
      continue
    fi

    if [ "$dir" = "zsh" ]; then
      zsh_pre_config
    elif [ "$dir" = "yazi" ]; then
      download_yazi_packages
    fi

    local SOURCE="$DOTFILES_PATH/.config/$dir"
    local TARGET="$HOME/.config/$dir"

    if [ -d "$SOURCE" ]; then
      backup_dir "$TARGET"

      dry_run ln -snf "$SOURCE" "$TARGET"
      dry_run success "Linked: $SOURCE -> $TARGET"

    else
      dry_run error "Directory '$dir' not found in '$DOTFILES_PATH'. Skipping..."
    fi
  done
}

#######
# Symlinks the starship.toml file in the repo's own .config/ to user's ~/.config/
#
# Relies on backup_dir function to make the backup before perform the symlinking.
#######
symlink_starship_config_file() {
  dry_run printf "\n%s\n" "Symlinking starship configuration file (starship.toml)..."

  backup_dir "$HOME/.config/starship.toml"
  dry_run ln -snf "$DOTFILES_PATH/.config/starship.toml" "$HOME/.config/starship.toml"

  dry_run success "Linked file: starship.toml"
}

#######
# Sets up the Greetd display manager (a.k.a login manager).
#
# Applies the new configurations and back up the old ones if greetd is already active.
# Automatically enables greetd if there is no other login manager.
#
# Arguments:
#   $1 - Boolean ('true' or 'false'). If 'true' and there is other DM enable, replaces it with Greetd.
#
# Requires:
#   Active sudo privileges. The caller must ensure the user is already authenticated
#   (e.g., by running `sudo -v` beforehand) as this function does not prompt for a password.
#
# Returns:
#   1 - If sudo privileges are missing/expired.
#   2 - If a different display manager is currently active and replacement was not requested.
######
configure_login_manager() {
  if ! sudo -n true 2>/dev/null; then
    return 1
  fi

  local DM_NAME=""
  if systemctl is-active --quiet display-manager.service; then
    DM_NAME=$(basename "$(readlink /etc/systemd/system/display-manager.service)" | sed 's/.service//')
  fi

  if [ -z "$DM_NAME" ]; then
    dry_run info "No enabled login manager was found. Activating Greetd..."

    if [ -d "/etc/greetd" ] || [ -L "/etc/greetd" ]; then
      dry_run sudo mv /etc/greetd "$BACKUP_DIR/"
    fi

    dry_run sudo ln -snf "$DOTFILES_PATH/greetd" "/etc/greetd"

    dry_run sudo systemctl enable greetd.service
    dry_run success "The login manager Greetd with Tuigreet has been enabled!"

  elif [ "$DM_NAME" = "greetd" ]; then
    dry_run info "Aplying new configurations to Greetd..."

    if [ -d "/etc/greetd" ] || [ -L "/etc/greetd" ]; then
      dry_run sudo mv /etc/greetd "$BACKUP_DIR/"
    fi

    dry_run sudo ln -snf "$DOTFILES_PATH/greetd" "/etc/greetd"

  else
    local REPLACE_DM="$1"
    if [ "$REPLACE_DM" = "true" ]; then
      dry_run sudo ln -snf "$DOTFILES_PATH/greetd" "/etc/greetd"

      dry_run sudo systemctl disable "$DM_NAME"
      dry_run sudo systemctl enable greetd.service

      dry_run success "$DM_NAME disabled and Greetd enabled!"
    else
      dry_run warn "Unable to configure Greetd. $DM_NAME is already active."
      return 2
    fi
  fi
}

build_bat_themes() {
  dry_run info "Building bat themes..."

  if command -v bat &>/dev/null; then
    dry_run bat cache --build
  else
    dry_run warn "The 'bat' command isn't available. Unable to build its themes." "The setup will proceed."
  fi
}

customize_icons() {
  dry_run printf "%s\n" "Customizing icons with Catppuccin Mocha..."

  if command -v papirus-folders &>/dev/null; then
    dry_run papirus-folders -C cat-mocha-flamingo --theme Papirus-Dark
  else
    dry_run warn "Package papirus-folders not founded. Verify the installation."
  fi
}

#######
# Performs a (basic) set up of the environment to create and manage VMs.
#
# This function doesn't configures bridge networks for example. Its scope is limited to configure
# the machine in a way that it can be used to instantiate VMs after a reboot, but more specific
# configurations are up to the user.
#
# Requires:
#   Active sudo privileges. The caller must ensure the user is already authenticated
#   (e.g., by running `sudo -v` beforehand) as this function does not prompt for a password.
#
# Returns:
#   1 - If sudo privileges are missing/expired.
#   3 - If the hardware doesn't supports virtualization.
#######
setup_vm_environment() {
  if ! sudo -n true 2>/dev/null; then
    return 1
  fi

  dry_run "$(lscpu | grep -E -q "vmx|svm|VT-x|AMD-V")"

  if ! $?; then
    dry_run warn "Your hardware doesn't support virtualization." "Related packages won't be installed."
    return 3
  fi

  dry_run info "Installing virtualization packages..."
  dry_run sudo pacman -Syu --needed --noconfirm "${VIRTUALIZATION_PACKAGES[@]}"
  dry_run success "Pacman packages installed"

  dry_run info "Adding your user in libvirt and kvm groups"
  dry_run sudo usermod -aG libvirt,kvm "$USER"

  dry_run info "Enabling required daemons"
  dry_run sudo systemctl enable virtqemud.socket virtnetworkd.socket virtstoraged.socket virtnodedevd.socket

  dry_run info "Starting virsh's default network"
  dry_run sudo virsh net-start default
  dry_run sudo virsh net-autostart default

  dry_run success "VM environment basic configuration completed!" \
    "Remember to restart your PC to apply groups and daemons change"
}
