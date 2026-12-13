#!/usr/bin/env bash
set -Eeuo pipefail

# Debian 13 (Trixie) sandbox bootstrap. Run as root inside the CT.
DEV_USER=dev
DEV_HOME=/home/dev
NVM_VERSION=v0.40.8
PROFILE_CHOICE=
ASSUME_YES=0
DOCKER_STATUS=not-installed
PING_STATUS=not-configured
CURRENT_STEP=start

usage() {
  cat <<'HELP'
Usage: bash setup.sh [--profile base|base+|dev|dev+] [--yes]

Without options, the script asks which profile to install on /dev/tty.
--yes selects the dev profile by default.
HELP
}

while (($#)); do
  case "$1" in
    --profile)
      [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 2; }
      PROFILE_CHOICE=$2
      shift 2 ;;
    --yes) ASSUME_YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done

case "$PROFILE_CHOICE" in ''|base|base+|dev|dev+) ;; *) echo 'Invalid --profile' >&2; exit 2 ;; esac

if [[ $EUID -ne 0 ]]; then echo 'Run as root inside the Debian CT.' >&2; exit 1; fi
# shellcheck disable=SC1091
source /etc/os-release
if [[ ${ID:-} != debian || ${VERSION_ID:-} != 13 || ${VERSION_CODENAME:-} != trixie ]]; then
  echo 'This script supports Debian 13 Trixie only.' >&2; exit 1
fi
if command -v pveversion >/dev/null 2>&1 || dpkg-query -W -f='${db:Status-Abbrev}' pve-manager 2>/dev/null | grep -q '^ii'; then
  echo 'Proxmox VE host detected. Run this script inside a Debian 13 CT, not on the Proxmox host.' >&2
  exit 1
fi
if [[ ! -s /root/.ssh/authorized_keys ]]; then
  echo 'Missing /root/.ssh/authorized_keys. Add a root SSH public key when creating the CT, then rerun.' >&2
  exit 1
fi
if [[ ! -r /dev/tty && $ASSUME_YES -eq 0 ]]; then
  echo 'Interactive mode needs a terminal. Use --yes with optional --profile.' >&2; exit 1
fi

step() { CURRENT_STEP=$1; printf '\n==> %s\n' "$1"; }
on_error() { printf '\nFailed at: %s (line %s). Fix the error and rerun the script.\n' "$CURRENT_STEP" "$1" >&2; }
trap 'on_error "$LINENO"' ERR
ask() {
  local answer
  while true; do
    read -r -p "$1" answer </dev/tty
    case "${answer:-$2}" in
      base|base+|dev|dev+) REPLY="${answer:-$2}"; return ;;
      *) printf 'Wybierz base, base+, dev albo dev+.\n' ;;
    esac
  done
}

printf 'Debian 13 sandbox\n\n'
printf 'Base: Git/LFS, SSH, narzędzia terminalowe i sieciowe, użytkownik dev.\n'
printf 'Base+: wszystko z Base + Docker Engine i Compose.\n'
printf 'Dev: wszystko z Base + Node LTS, Python, kompilatory i agenci CLI.\n'
printf 'Dev+: wszystko z Dev + Docker Engine i Compose.\n'
if [[ -z $PROFILE_CHOICE ]]; then
  if ((ASSUME_YES)); then PROFILE_CHOICE=dev
  else ask 'Który profil? [base/base+/dev/dev+] (dev): ' dev; PROFILE_CHOICE=$REPLY; fi
fi

printf '\nWybrany profil: %s\n' "$PROFILE_CHOICE"

step 'Update and upgrade Debian'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade

step 'Install base packages'
apt-get install -y --no-install-recommends \
  ca-certificates curl wget git git-lfs openssh-client openssh-server sudo \
  htop btop tmux nano vim jq ripgrep fd-find tree \
  iproute2 iputils-ping dnsutils netcat-openbsd traceroute \
  less unzip xz-utils

step 'Allow unprivileged ping'
install -d /etc/sysctl.d
# Allow unprivileged users to use ICMP echo sockets
echo 'net.ipv4.ping_group_range = 0 65535' \
  > /etc/sysctl.d/99-ping.conf
if read -r ping_min ping_max < /proc/sys/net/ipv4/ping_group_range &&
   [[ $ping_min == 0 && $ping_max == 65535 ]]; then
  PING_STATUS=active
elif printf '0 65535\n' > /proc/sys/net/ipv4/ping_group_range; then
  PING_STATUS=active
else
  PING_STATUS='saved in /etc/sysctl.d; runtime change blocked by CT'
  printf 'Could not apply ping_group_range now; check CT permissions.\n' >&2
fi

step 'Prepare dev user'
if ! id "$DEV_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash "$DEV_USER"
else
  [[ $(getent passwd "$DEV_USER" | cut -d: -f6) == "$DEV_HOME" ]] || { echo 'Existing dev user has a different home directory.' >&2; exit 1; }
  usermod -s /bin/bash "$DEV_USER"
fi
DEV_GROUP=$(id -gn "$DEV_USER")
shadow_password=$(getent shadow "$DEV_USER" | cut -d: -f2)
case "$shadow_password" in
  '!'*|'*'*) ;;
  *) passwd -l "$DEV_USER" >/dev/null ;;
esac
for privileged_group in sudo docker; do
  if id -nG "$DEV_USER" | tr ' ' '\n' | grep -Fxq "$privileged_group"; then
    gpasswd -d "$DEV_USER" "$privileged_group"
  fi
done
install -d -m 0700 -o "$DEV_USER" -g "$DEV_GROUP" "$DEV_HOME/.ssh"
if [[ -L $DEV_HOME/.ssh/authorized_keys ]]; then
  echo 'Refusing to modify a symlinked dev authorized_keys file.' >&2
  exit 1
fi
touch "$DEV_HOME/.ssh/authorized_keys"
chown "$DEV_USER:$DEV_GROUP" "$DEV_HOME/.ssh/authorized_keys"
chmod 0600 "$DEV_HOME/.ssh/authorized_keys"
while IFS= read -r ssh_key || [[ -n $ssh_key ]]; do
  [[ -n $ssh_key ]] || continue
  if ! grep -Fxq -- "$ssh_key" "$DEV_HOME/.ssh/authorized_keys"; then
    printf '%s\n' "$ssh_key" >> "$DEV_HOME/.ssh/authorized_keys"
  fi
done < /root/.ssh/authorized_keys
git lfs install --system
if command -v systemctl >/dev/null 2>&1; then
  systemctl enable --now ssh
fi
LINGER_STATUS='not enabled (loginctl unavailable)'
if command -v loginctl >/dev/null 2>&1; then
  if loginctl enable-linger "$DEV_USER"; then LINGER_STATUS=enabled
  else LINGER_STATUS='failed'; echo "Warning: loginctl enable-linger $DEV_USER failed." >&2; fi
fi

if [[ $PROFILE_CHOICE == dev || $PROFILE_CHOICE == dev+ ]]; then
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
    install_global_npm() {
      local package=$1
      shift
      if npm list -g --depth=0 "$package" >/dev/null 2>&1; then
        printf "Already installed: %s\n" "$package"
      else
        printf "Installing: %s\n" "$package"
        npm install -g --no-audit --no-fund "$@" "$package"
      fi
    }
    install_global_npm @openai/codex
    install_global_npm @google/gemini-cli
    install_global_npm @opencode/cli
    install_global_npm @earendil-works/pi-coding-agent --ignore-scripts
  '

  step 'Install uv and Claude Code for dev'
  if [[ -x $DEV_HOME/.local/bin/uv ]]; then
    printf 'Already installed: uv\n'
  else
    runuser -u "$DEV_USER" -- env HOME="$DEV_HOME" pipx install uv
  fi
  if [[ -x $DEV_HOME/.local/bin/claude ]]; then
    printf 'Already installed: Claude Code\n'
  else
    installer=$(mktemp)
    trap 'rm -f "$installer"' EXIT
    curl -fsSL https://claude.ai/install.sh -o "$installer"
    chmod 644 "$installer"
    runuser -u "$DEV_USER" -- env HOME="$DEV_HOME" bash "$installer"
    rm -f "$installer"
    trap - EXIT
  fi

  step 'Install T3 Code for dev'
  if [[ -x $DEV_HOME/.local/bin/t3 ]]; then
    printf 'Already installed: T3 Code\n'
  else
    installer=$(mktemp)
    trap 'rm -f "$installer"' EXIT
    curl -fsSL https://t3.codes/install.sh -o "$installer"
    chmod 644 "$installer"
    runuser -u "$DEV_USER" -- env HOME="$DEV_HOME" sh "$installer"
    rm -f "$installer"
    trap - EXIT
  fi
fi

if [[ $PROFILE_CHOICE == base+ || $PROFILE_CHOICE == dev+ ]]; then
  step 'Install Docker from the official apt repository'
  for pkg in docker.io docker-compose docker-doc docker-buildx podman-docker containerd runc; do
    if dpkg-query -W -f='${db:Status-Abbrev}' "$pkg" 2>/dev/null | grep -q '^ii'; then
      echo "Conflicting package installed: $pkg. Remove it manually and rerun the $PROFILE_CHOICE profile." >&2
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
printf 'Unprivileged ping: %s\n' "$PING_STATUS"
printf 'Linger for %s: %s\n' "$DEV_USER" "$LINGER_STATUS"
printf 'dev: SSH key copied from root, password locked, no sudo or docker group.\n'
printf 'Base: Git/LFS, SSH, network and shell tools installed.\n'
if [[ $PROFILE_CHOICE == dev || $PROFILE_CHOICE == dev+ ]]; then
  printf 'Dev: NVM/Node LTS, npm/npx, Python/pip/venv/pipx/uv, build tools, Codex, Claude, Gemini, OpenCode, pi and T3 Code installed.\n'
  printf 'Open a new dev shell to load NVM and ~/.local/bin.\n'
fi
if [[ $PROFILE_CHOICE == base+ || $PROFILE_CHOICE == dev+ ]]; then
  printf 'Use Docker as root inside the CT.\n'
fi
printf 'Debian fd command is fdfind.\n'
