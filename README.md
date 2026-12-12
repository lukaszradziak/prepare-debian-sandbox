# Debian 13 sandbox dla Proxmox CT

## Utworzenie CT

Na swoim komputerze wyświetl klucz przez `cat ~/.ssh/id_ed25519.pub`. Na **hoście Proxmox** uruchom poniższe polecenie, wklej całą linię klucza i naciśnij Enter:

```bash
read -r -p 'Wklej klucz publiczny SSH: ' CT_SSH_PUBKEY
```

Następnie, w tej samej sesji Bash, utwórz kontener (dostosuj nazwę szablonu i magazynu, jeśli są inne):

```bash
pct create 9000 "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst" \
  --hostname debian-base \
  --ostype debian \
  --unprivileged 1 \
  --features nesting=1 \
  --cores 4 \
  --memory 4096 \
  --swap 2048 \
  --rootfs local-lvm:64 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp,firewall=1 \
  --onboot 0 \
  --tags 'template;base' \
  --timezone Europe/Warsaw \
  --ssh-public-keys <(printf '%s\n' "$CT_SSH_PUBKEY") \
  --cmode shell
```

Klucz trafi do konta `root` w CT, a instalator skopiuje go potem do konta `dev`. Nie trzeba tworzyć pliku z kluczem na hoście Proxmox. [Opcja `--ssh-public-keys` w dokumentacji Proxmox](https://github.com/proxmox/pve-docs/blob/master/generated/pct.1-synopsis.adoc).

Potem uruchom CT i wejdź do jego konsoli: `pct start 9000 && pct enter 9000`.
Tag `template` jest tylko etykietą; po konfiguracji kontener można zamienić w szablon przez `pct shutdown 9000 && pct template 9000` na hoście.

## Konfiguracja wewnątrz CT

Uruchom jako `root` **wewnątrz czystego kontenera Debian 13**, nie na hoście Proxmox VE:

```bash
if command -v pveversion >/dev/null 2>&1; then
  echo 'To host Proxmox VE. Uruchom tę komendę wewnątrz Debian CT.'
else
  apt-get update && apt-get install -y curl && \
  curl -fsSLo /tmp/setup.sh \
    https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/setup.sh && \
  bash /tmp/setup.sh
fi
```

Kreator zapyta o profil **Base**, **Dev** lub **Dev+** i krótko pokaże różnice. Na początku aktualizuje system, a na końcu pokazuje podsumowanie.

## Co instaluje

| Oprogramowanie | Base | Dev | Dev+ |
| --- | :---: | :---: | :---: |
| Debian 13: aktualizacja systemu | ✓ | ✓ | ✓ |
| Git, Git LFS, SSH, curl, wget | ✓ | ✓ | ✓ |
| htop, btop, tmux, nano, vim | ✓ | ✓ | ✓ |
| jq, ripgrep, `fdfind`, tree | ✓ | ✓ | ✓ |
| Narzędzia sieciowe, użytkownik `dev` z kluczem SSH | ✓ | ✓ | ✓ |
| Ping bez uprawnień root (`ping_group_range`) | ✓ | ✓ | ✓ |
| NVM, Node.js LTS, npm, npx | — | ✓ | ✓ |
| Python, pip, venv, pipx, uv | — | ✓ | ✓ |
| GCC, G++, Make, CMake | — | ✓ | ✓ |
| Codex CLI, Claude Code CLI | — | ✓ | ✓ |
| Gemini CLI, OpenCode, pi | — | ✓ | ✓ |
| T3 Code CLI (`t3`) | — | ✓ | ✓ |
| Docker Engine i Compose | — | — | ✓ |

Konto `dev` loguje się skopiowanym kluczem SSH; logowanie hasłem jest zablokowane. Nie należy do grup `sudo` ani `docker`. W profilu Dev+ Docker działa z konta `root` w CT i może wymagać włączenia `nesting` w ustawieniach Proxmox.

Przykład tworzenia CT przydziela 4 GB RAM, zgodnie z [zaleceniem Gemini CLI](https://github.com/google-gemini/gemini-cli/blob/main/docs/get-started/installation.mdx).
