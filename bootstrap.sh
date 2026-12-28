#!/bin/bash

# --- Global variables needed across the script ---
export DOTFILES_PATH
DOTFILES_PATH=$(dirname "$(realpath "$0")")
export DRY_RUN_MODE=false

STARSHIP=true
LOGIN_MANAGER=true
PACMAN=true
REPLACE_DM=false

SKIP_DOWNLOADS=false
SKIP_AUR=false
SKIP_GPU=false
SKIP_GPU_DRIVERS=false
VM_FEATURES=false

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
export BACKUP_DIR="$HOME/.rice_backup_$TIMESTAMP"
# ------------------------------------------------

source "$DOTFILES_PATH/lib/logging.sh"
source "$DOTFILES_PATH/lib/dry-run.sh"
source "$DOTFILES_PATH/lib/setup.sh"

declare -A CONFIG_DIRS=(
  [hypr]=true
  [waybar]=true
  [wofi]=true
  [swaync]=true
  [kitty]=true
  [Kvantum]=true
  [fastfetch]=true
  [nvim]=true
  [gtk-3.0]=true
  [gtk-4.0]=true
  [qt5ct]=true
  [qt6ct]=true
  [zsh]=true
  [bat]=true
  [cava]=true
  [yazi]=true
)

help_menu() {
  cat <<'EOF'

Usage: setup.sh [OPTIONS]

Sets up the rice by downloading dependencies, backing up previous configs,
and symlinking the repo's configurations to your system.

Options:
  -d, --dry-run           Print commands but do not execute them (test mode)

  --no-kvantum            Skip Kvantum configuration
  --no-fastfetch          Skip Fastfetch configuration
  --no-hyprland           Skip Hyprland configuration
  --no-kitty              Skip Kitty terminal configuration
  --no-nvim               Skip Neovim configuration
  --no-swaync             Skip SwayNC configuration
  --no-waybar             Skip Waybar configuration
  --no-wofi               Skip Wofi configuration
  --no-zsh                Skip Zsh configuration
  --no-starship           Skip Starship plugin configuration
  --no-greetd             Skip Greetd login manager configuration (requires sudo)
  --no-pacman-conf        Skip pacman.conf file optimizations (doesn't automatically activate parallel downloads, ILoveCandy, and multilib)
  --no-downloads          Skip both pacman and AUR package downloads
  --no-aur-downloads      Skip only AUR package downloads
  --no-gpu-drivers        Skip dedicated GPU driver downloads
  --no-gpu-config         Skip all GPU configurations, including driver downloads
  --no-gtk                Skip GTK3 and GTK4 configuration
  --no-qt                 Skip Qt5 and Qt6 configuration
  --no-bat                Skip Bat configuration
  --no-cava               Skip Cava configuration
  --no-yazi               Skip Yazi configuration

  --replace-dm            Replace the previous login manager if there is other than Greetd active

  --vm-management         Set up Virtual Machines management tools (powered by KVM, QEMU and libvirt) by downloading required packages
                          and enabling daemons.
                          * This flag can only affect machines that support virtualization.
                          * It only performs basic configurations, further details and configs are up to you.

  -h, --help              Display this help and exit

NOTES:
  At the start of the script, you will be prompted for sudo permissions to configure the pacman.conf file, greetd and install pacman and AUR packages.
  You can audit the full package list by checking the './lib/packages.sh' file.

  Existing configurations (except those that are skipped by --no-* flags) will be backed up to ~/.rice_backup_TIMESTAMP before creating symlinks.
EOF
}

parse_cli_args() {
  while [[ "$#" -gt 0 ]]; do
    case $1 in
    "--dry-run" | "-d")
      DRY_RUN_MODE=true
      shift
      ;;
    "--no-kvantum")
      CONFIG_DIRS["Kvantum"]=false
      shift
      ;;
    "--no-fastfetch")
      CONFIG_DIRS["fastfetch"]=false
      shift
      ;;
    "--no-hyprland")
      CONFIG_DIRS["hypr"]=false
      shift
      ;;
    "--no-kitty")
      CONFIG_DIRS["kitty"]=false
      shift
      ;;
    "--no-nvim")
      CONFIG_DIRS["nvim"]=false
      shift
      ;;
    "--no-swaync")
      CONFIG_DIRS["swaync"]=false
      shift
      ;;
    "--no-waybar")
      CONFIG_DIRS["waybar"]=false
      shift
      ;;
    "--no-wofi")
      CONFIG_DIRS["wofi"]=false
      shift
      ;;
    "--no-zsh")
      CONFIG_DIRS["zsh"]=false
      shift
      ;;
    "--no-starship")
      STARSHIP=false
      shift
      ;;
    "--no-greetd")
      LOGIN_MANAGER=false
      shift
      ;;
    "--no-pacman-conf")
      PACMAN=false
      shift
      ;;
    "--no-downloads")
      SKIP_DOWNLOADS=true
      shift
      ;;
    "--no-aur-downloads")
      SKIP_AUR=true
      shift
      ;;
    "--no-gpu-drivers")
      SKIP_GPU_DRIVERS=true
      shift
      ;;
    "--no-gpu-config")
      SKIP_GPU=true
      shift
      ;;
    "--no-gtk")
      CONFIG_DIRS["gtk-3.0"]=false
      CONFIG_DIRS["gtk-4.0"]=false
      shift
      ;;
    "--no-qt")
      CONFIG_DIRS["qt5ct"]=false
      CONFIG_DIRS["qt6ct"]=false
      shift
      ;;
    "--no-bat")
      CONFIG_DIRS["bat"]=false
      shift
      ;;
    "--no-cava")
      CONFIG_DIRS["cava"]=false
      shift
      ;;
    "--no-yazi")
      CONFIG_DIRS["yazi"]=false
      shift
      ;;
    "--replace-dm")
      REPLACE_DM=true
      shift
      ;;
    "--vm-management")
      VM_FEATURES=true
      shift
      ;;
    "--help" | "-h")
      help_menu
      exit 0
      ;;
    *)
      error "Unknow flag: $1 " "Use --help or -h to see the available options."
      exit 1
      ;;
    esac
  done
}

parse_cli_args "$@"

printf "%b%s%b\n" "$BLUE" "Starting Arch Linux rice setup..." "$NO_COLOR"

if $DRY_RUN_MODE; then
  printf "\n%b%s\n" "$YELLOW" "--- DRY RUN MODE ACTIVATED ---"
  printf "%s%b\n" "Commands will be printed, but not executed." "$NO_COLOR"

else
  info "This script will create a backup of some configuration directories (if they exist)" \
    "Directories to backup: ${!CONFIG_DIRS[*]} and greetd" \
    "Backup path: $BACKUP_DIR" \
    "Proceed? [Y/n] "
  read -r confirm

  confirm=$(printf "%s" "$confirm" | tr '[:upper:]' '[:lower:]')

  if [[ "$confirm" == "n" || "$confirm" == "no" ]]; then
    info "Script interrupted by the user."
    exit 1
  fi

  printf "%s\n" "Please enter your password to allow package downloads"
  sudo -v

  while true; do
    sudo -n -v
    sleep 60
    kill -0 "$$" || exit
  done 2>/dev/null &

  if $PACMAN; then
    setup_pacman_conf
  fi

  if ! $SKIP_GPU; then
    SKIP_GPU_DRIVERS="$SKIP_GPU_DRIVERS" "$DOTFILES_PATH/scripts/gpu-config.sh"
  fi
fi

if ! $SKIP_DOWNLOADS; then
  SKIP_AUR="$SKIP_AUR" "$DOTFILES_PATH/scripts/package-installation.sh"
fi

symlink_config_dirs

build_bat_themes

customize_icons

if $STARSHIP; then
  symlink_starship_config_file
fi

if $LOGIN_MANAGER; then
  configure_login_manager "$REPLACE_DM"
fi

if $VM_FEATURES; then
  setup_vm_environment
fi

success "Script executed successfully!" "Reboot your PC and enjoy your Arch Linux with Hyprland!"
