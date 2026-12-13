#!/usr/bin/env bash
set -Eeuo pipefail

# Run as root on the Proxmox VE host: create a Debian 13 CT and configure it.
PROFILE=${1:-}
CT_ID=${2:-}
CT_NAME=${3:-}
TEMPLATE_STORAGE=${SANDBOX_TEMPLATE_STORAGE:-local}
ROOT_STORAGE=${SANDBOX_ROOT_STORAGE:-local-lvm}
NETWORK_BRIDGE=${SANDBOX_BRIDGE:-vmbr0}
SOURCE_URL=https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/setup.sh
CURRENT_STEP=start

usage() {
  cat <<'HELP'
Użycie: bash create-ct.sh [base|base+|dev|dev+] [ID] [nazwa]
Bez argumentów skrypt pyta o profil, ID i nazwę. Nazwa ma domyślną wartość
zależną od profilu. Klucz publiczny SSH należy wkleić po wyświetleniu pytania.
HELP
}

if [[ $PROFILE == -h || $PROFILE == --help ]]; then usage; exit 0; fi
if (($# > 3)); then usage >&2; exit 2; fi
if [[ $EUID -ne 0 ]]; then echo 'Uruchom jako root na hoście Proxmox VE.' >&2; exit 1; fi
if ! command -v pveversion >/dev/null 2>&1 || ! command -v pct >/dev/null 2>&1; then
  echo 'To nie jest host Proxmox VE. Uruchom skrypt na hoście, nie w CT.' >&2
  exit 1
fi
if [[ ! -r /dev/tty ]]; then
  echo 'Wymagany jest terminal do wklejenia klucza publicznego SSH.' >&2
  exit 1
fi

step() { CURRENT_STEP=$1; printf '\n==> %s\n' "$1"; }
on_error() { printf '\nBłąd podczas: %s (linia %s). CT nie został automatycznie usunięty.\n' "$CURRENT_STEP" "$1" >&2; }
trap 'on_error "$LINENO"' ERR

printf 'Debian 13 sandbox na Proxmox VE\n'
printf 'base: narzędzia podstawowe | base+: base + Docker\n'
printf 'dev: base + środowisko programistyczne | dev+: dev + Docker\n\n'
if [[ -z $PROFILE ]]; then read -r -p 'Profil [base/base+/dev/dev+] (dev): ' PROFILE </dev/tty; fi
PROFILE=${PROFILE:-dev}
case "$PROFILE" in base|base+|dev|dev+) ;; *) echo 'Nieprawidłowy profil.' >&2; exit 2 ;; esac
case "$PROFILE" in
  base) DEFAULT_ID=9000 ;;
  base+) DEFAULT_ID=9003 ;;
  dev) DEFAULT_ID=9001 ;;
  dev+) DEFAULT_ID=9002 ;;
esac

if [[ -z $CT_ID ]]; then read -r -p "ID kontenera ($DEFAULT_ID): " CT_ID </dev/tty; fi
CT_ID=${CT_ID:-$DEFAULT_ID}
if [[ ! $CT_ID =~ ^[1-9][0-9]{2,8}$ ]]; then
  echo 'ID musi być liczbą od 100 do 999999999.' >&2; exit 2
fi

DEFAULT_NAME="debian-${PROFILE/+/-plus}"
if [[ -z $CT_NAME ]]; then read -r -p "Nazwa kontenera ($DEFAULT_NAME): " CT_NAME </dev/tty; fi
CT_NAME=${CT_NAME:-$DEFAULT_NAME}
if [[ ! $CT_NAME =~ ^[a-z0-9][a-z0-9.-]*$ || ${#CT_NAME} -gt 253 || $CT_NAME == *[.-] ]]; then
  echo 'Nazwa może zawierać małe litery, cyfry, kropki i myślniki.' >&2; exit 2
fi
if pct status "$CT_ID" >/dev/null 2>&1; then
  echo "CT $CT_ID już istnieje. Wybierz inne ID." >&2; exit 1
fi

printf 'Wklej klucz publiczny SSH (wynik cat ~/.ssh/id_ed25519.pub na Twoim komputerze):\n'
read -r SSH_PUBLIC_KEY </dev/tty
if [[ ! $SSH_PUBLIC_KEY =~ ^(ssh-|ecdsa-|sk-)[^[:space:]]+[[:space:]]+[^[:space:]]+ ]]; then
  echo 'To nie wygląda na klucz publiczny SSH. Wklej zawartość pliku .pub.' >&2
  exit 2
fi

TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT
step 'Pobieranie skryptu konfiguracji CT'
curl -fsSL "$SOURCE_URL" -o "$TEMP_DIR/setup.sh"

step 'Wyszukiwanie szablonu Debian 13'
TEMPLATE=$(pveam list "$TEMPLATE_STORAGE" | awk -v prefix="$TEMPLATE_STORAGE:vztmpl/debian-13-standard_" 'index($1,prefix)==1 {print $1}' | sort -V | tail -n 1)
if [[ -z $TEMPLATE ]]; then
  pveam update
  TEMPLATE_NAME=$(pveam available --section system | awk '$2 ~ /^debian-13-standard_.*_amd64\.tar\.zst$/ {print $2}' | sort -V | tail -n 1)
  if [[ -z $TEMPLATE_NAME ]]; then
    echo 'Nie znaleziono szablonu Debian 13 w pveam.' >&2
    exit 1
  fi
  pveam download "$TEMPLATE_STORAGE" "$TEMPLATE_NAME"
  TEMPLATE="$TEMPLATE_STORAGE:vztmpl/$TEMPLATE_NAME"
fi
printf 'Szablon: %s\n' "$TEMPLATE"

step "Tworzenie CT $CT_ID ($CT_NAME, $PROFILE)"
PROFILE_TAG=${PROFILE/+/-plus}
CT_FEATURES=nesting=1
if [[ $PROFILE == base+ || $PROFILE == dev+ ]]; then CT_FEATURES=nesting=1,keyctl=1; fi
pct create "$CT_ID" "$TEMPLATE" \
  --hostname "$CT_NAME" \
  --ostype debian \
  --unprivileged 1 \
  --features "$CT_FEATURES" \
  --cores 4 \
  --memory 4096 \
  --swap 2048 \
  --rootfs "$ROOT_STORAGE:64" \
  --net0 "name=eth0,bridge=$NETWORK_BRIDGE,ip=dhcp,firewall=1" \
  --onboot 0 \
  --tags "sandbox;$PROFILE_TAG" \
  --timezone Europe/Warsaw \
  --ssh-public-keys <(printf '%s\n' "$SSH_PUBLIC_KEY") \
  --cmode shell

step 'Uruchamianie CT i kopiowanie skryptu'
pct start "$CT_ID"
pct push "$CT_ID" "$TEMP_DIR/setup.sh" /root/prepare-debian-sandbox.sh

step "Instalacja profilu $PROFILE wewnątrz CT"
pct exec "$CT_ID" -- bash /root/prepare-debian-sandbox.sh --profile "$PROFILE" --yes

printf '\nGotowe: CT %s (%s), profil %s.\n' "$CT_ID" "$CT_NAME" "$PROFILE"
printf 'Wejście do CT: pct enter %s\n' "$CT_ID"
