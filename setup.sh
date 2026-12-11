#!/usr/bin/env bash
set -Eeuo pipefail

# Debian 13 (Trixie) sandbox bootstrap. Run as root inside the CT.
DEV_USER=dev
DEV_HOME=/home/dev
NVM_VERSION=v0.40.8
PROFILE_CHOICE=
DOCKER_CHOICE=
DOCKER_GROUP_CHOICE=
ASSUME_YES=0
DOCKER_STATUS=not-selected
CURRENT_STEP=start

usage() {
  cat <<'HELP'
Usage: bash setup.sh [--profile base|dev] [--docker yes|no] [--docker-group yes|no] [--yes]

Without options, the script asks questions step by step on /dev/tty.
--yes uses defaults: dev profile, no Docker, no docker group.
HELP
}

while (($#)); do
  case "$1" in
    --profile|--docker|--docker-group)
      [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 2; }
      case "$1" in
        --profile) PROFILE_CHOICE=$2 ;;
        --docker) DOCKER_CHOICE=$2 ;;
        --docker-group) DOCKER_GROUP_CHOICE=$2 ;;
      esac
      shift 2 ;;
    --yes) ASSUME_YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done

case "$PROFILE_CHOICE" in ''|base|dev) ;; *) echo 'Invalid --profile' >&2; exit 2 ;; esac
case "$DOCKER_CHOICE" in ''|yes|no) ;; *) echo 'Invalid --docker' >&2; exit 2 ;; esac
case "$DOCKER_GROUP_CHOICE" in ''|yes|no) ;; *) echo 'Invalid --docker-group' >&2; exit 2 ;; esac

if [[ $EUID -ne 0 ]]; then echo 'Run as root inside the Debian CT.' >&2; exit 1; fi
# shellcheck disable=SC1091
source /etc/os-release
if [[ ${ID:-} != debian || ${VERSION_ID:-} != 13 || ${VERSION_CODENAME:-} != trixie ]]; then
  echo 'This script supports Debian 13 Trixie only.' >&2; exit 1
fi
if [[ ! -r /dev/tty && $ASSUME_YES -eq 0 ]]; then
  echo 'Interactive mode needs a terminal. Use --yes with optional flags.' >&2; exit 1
fi

step() { CURRENT_STEP=$1; printf '\n==> %s\n' "$1"; }
on_error() { printf '\nFailed at: %s (line %s). Fix the error and rerun the script.\n' "$CURRENT_STEP" "$1" >&2; }
trap 'on_error "$LINENO"' ERR
ask() {
  local answer
  while true; do
    read -r -p "$1" answer </dev/tty
    case "${answer:-$2}" in
      "$2"|"$3") REPLY="${answer:-$2}"; return ;;
      *) printf 'Choose %s or %s.\n' "$2" "$3" ;;
    esac
  done
}

printf 'Debian 13 sandbox setup\n'
if [[ -z $PROFILE_CHOICE ]]; then
  if ((ASSUME_YES)); then PROFILE_CHOICE=dev
  else ask 'Profile [base/dev] (dev): ' dev base; PROFILE_CHOICE=$REPLY; fi
fi
if [[ -z $DOCKER_CHOICE ]]; then
  if ((ASSUME_YES)); then DOCKER_CHOICE=no
  else ask 'Install Docker? [no/yes] (no): ' no yes; DOCKER_CHOICE=$REPLY; fi
fi
if [[ $DOCKER_CHOICE == yes && -z $DOCKER_GROUP_CHOICE ]]; then
  if ((ASSUME_YES)); then DOCKER_GROUP_CHOICE=no
  else
    printf 'The docker group gives dev root-equivalent access inside the CT.\n'
    ask 'Add dev to docker group? [no/yes] (no): ' no yes
    DOCKER_GROUP_CHOICE=$REPLY
  fi
fi
if [[ $DOCKER_CHOICE == no && $DOCKER_GROUP_CHOICE == yes ]]; then
  echo '--docker-group yes requires --docker yes' >&2; exit 2
fi

printf '\nPlan: %s profile, Docker: %s, docker group: %s\n' "$PROFILE_CHOICE" "$DOCKER_CHOICE" "${DOCKER_GROUP_CHOICE:-no}"
if ((!ASSUME_YES)); then
  ask 'Proceed? [yes/no] (yes): ' yes no
  [[ $REPLY == yes ]] || { echo 'Cancelled.'; exit 0; }
fi

step 'Update and upgrade Debian'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade

step 'Install base packages'
apt-get install -y --no-install-recommends \
  ca-certificates curl wget git git-lfs openssh-client openssh-server \
  htop btop tmux nano vim jq ripgrep fd-find tree \
  iproute2 iputils-ping dnsutils netcat-openbsd traceroute \
  sudo less unzip xz-utils

step 'Prepare dev user'
if ! id "$DEV_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash "$DEV_USER"
  if [[ -r /dev/tty && $ASSUME_YES -eq 0 ]]; then
    printf 'Set a password for dev (needed for password login or sudo):\n'
    passwd "$DEV_USER" </dev/tty
  else
    printf 'dev account stays locked until a password or SSH key is configured.\n'
  fi
else
  [[ $(getent passwd "$DEV_USER" | cut -d: -f6) == "$DEV_HOME" ]] || { echo 'Existing dev user has a different home directory.' >&2; exit 1; }
  usermod -s /bin/bash "$DEV_USER"
fi
usermod -aG sudo "$DEV_USER"
git lfs install --system
if command -v systemctl >/dev/null 2>&1; then
  systemctl enable --now ssh
fi

if [[ $PROFILE_CHOICE == dev ]]; then
  step 'Install development packages'
  apt-get install -y --no-install-recommends python3 python3-pip python3-venv pipx \
    build-essential cmake pkg-config

  step 'Install NVM and latest Node.js LTS for dev'
  if [[ ! -f $DEV_HOME/.nvm/nvm.sh ]]; then
    runuser -u "$DEV_USER" -- git clone --quiet https://github.com/nvm-sh/nvm.git "$DEV_HOME/.nvm"
  fi
  runuser -u "$DEV_USER" -- git -C "$DEV_HOME/.nvm" fetch --quiet --tags origin
  runuser -u "$DEV_USER" -- git -C "$DEV_HOME/.nvm" checkout --quiet "$NVM_VERSION"
  runuser -u "$DEV_USER" -- touch "$DEV_HOME/.bashrc"
  if ! grep -Fq '# sandbox setup: user tools' "$DEV_HOME/.bashrc"; then
    runuser -u "$DEV_USER" -- bash -c 'cat >> "$HOME/.bashrc"' <<'PROFILE'

# sandbox setup: user tools
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
export PATH="$HOME/.local/bin:$PATH"
PROFILE
  fi
  runuser -u "$DEV_USER" -- env NVM_DIR="$DEV_HOME/.nvm" bash -c '
    set -Eeuo pipefail
    . "$NVM_DIR/nvm.sh"
    nvm install --lts
    nvm alias default "lts/*"
    npm install -g pnpm @openai/codex
  '

  step 'Install uv and Claude Code for dev'
  runuser -u "$DEV_USER" -- env HOME="$DEV_HOME" pipx install uv --force
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL https://claude.ai/install.sh -o "$installer"
  chmod 644 "$installer"
  runuser -u "$DEV_USER" -- env HOME="$DEV_HOME" bash "$installer"
  rm -f "$installer"
  trap - EXIT
fi

if [[ $DOCKER_CHOICE == yes ]]; then
  step 'Install Docker from the official apt repository'
  for pkg in docker.io docker-compose docker-doc docker-buildx podman-docker containerd runc; do
    if dpkg-query -W -f='${db:Status-Abbrev}' "$pkg" 2>/dev/null | grep -q '^ii'; then
      echo "Conflicting package installed: $pkg. Remove it manually and rerun with Docker enabled." >&2
      exit 1
    fi
  done
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  cat > /etc/apt/sources.list.d/docker.sources <<SOURCES
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: trixie
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
SOURCES
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  if [[ $DOCKER_GROUP_CHOICE == yes ]]; then usermod -aG docker "$DEV_USER"; fi
  DOCKER_STATUS=installed
  if command -v systemctl >/dev/null 2>&1; then
    if systemctl enable --now docker && systemctl is-active --quiet docker; then
      DOCKER_STATUS=running
    else
      DOCKER_STATUS='installed, daemon not running (check Proxmox CT nesting and permissions)'
    fi
  fi
fi

step 'Summary'
printf 'Profile: %s\nUser: %s\nDocker: %s\n' "$PROFILE_CHOICE" "$DEV_USER" "$DOCKER_STATUS"
printf 'Base: Git/LFS, SSH, network and shell tools installed.\n'
if [[ $PROFILE_CHOICE == dev ]]; then
  printf 'Dev: NVM/Node LTS, npm/npx/pnpm, Python/pip/venv/pipx/uv, build tools, Codex and Claude installed.\n'
  printf 'Open a new dev shell to load NVM and ~/.local/bin.\n'
fi
printf 'Debian fd command is fdfind.\n'
if [[ $DOCKER_GROUP_CHOICE == yes ]]; then printf 'Open a new dev session for docker group membership.\n'; fi
