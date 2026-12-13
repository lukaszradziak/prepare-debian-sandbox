# Debian 13 sandbox dla Proxmox CT

Na **hoście Proxmox VE**, jako `root`, skopiuj i uruchom:

```bash
curl -fsSLo /tmp/create-ct.sh \
  https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/create-ct.sh && \
bash /tmp/create-ct.sh
```

Skrypt zapyta o profil (`base`, `base+`, `dev`, `dev+`), ID kontenera (domyślnie odpowiednio `9000`, `9003`, `9001`, `9002`) i nazwę (`debian-base`, `debian-base-plus`, `debian-dev`, `debian-dev-plus`). Na końcu wklej **klucz publiczny SSH** z własnego komputera, np. wynik `cat ~/.ssh/id_ed25519.pub`. Klucz trafi do kont `root` i `dev` w CT; konto `dev` nie ma hasła ani uprawnień `sudo`.

Możesz podać trzy pierwsze wartości od razu, np. `bash /tmp/create-ct.sh dev+ 9002 debian-docker`. Klucz nadal wklejasz po wyświetleniu pytania.

Skrypt używa magazynów `local` (szablon) i `local-lvm` (dysk) oraz mostu `vmbr0`. W razie innych nazw można ustawić zmienne `SANDBOX_TEMPLATE_STORAGE`, `SANDBOX_ROOT_STORAGE` i `SANDBOX_BRIDGE` przed uruchomieniem.

## Co tworzy

CT z Debianem 13, 4 CPU, 4 GB RAM, 2 GB swap, dyskiem 64 GB, DHCP, firewallem Proxmox i `nesting=1`. Base+ i Dev+ włączają dodatkowo `keyctl=1` dla Dockera. Jeśli szablonu Debiana 13 nie ma na hoście, skrypt pobiera go przez `pveam`. Potem uruchamia CT i instaluje wybrany profil. Po zakończeniu wejdź do niego przez `pct enter ID` lub zaloguj się kluczem SSH jako `dev`.

| Oprogramowanie | Base | Base+ | Dev | Dev+ |
| --- | :---: | :---: | :---: | :---: |
| Aktualizacja Debiana 13, Git, Git LFS, SSH, curl, wget, `sudo` | ✓ | ✓ | ✓ | ✓ |
| htop, btop, tmux, nano, vim | ✓ | ✓ | ✓ | ✓ |
| jq, ripgrep, `fdfind`, tree, narzędzia sieciowe | ✓ | ✓ | ✓ | ✓ |
| Użytkownik `dev` z kluczem SSH i lingerem systemd, ping bez root | ✓ | ✓ | ✓ | ✓ |
| NVM, Node.js LTS, npm, npx | — | — | ✓ | ✓ |
| Python, pip, venv, pipx, uv | — | — | ✓ | ✓ |
| GCC, G++, Make, CMake | — | — | ✓ | ✓ |
| Codex, Claude Code, Gemini CLI, OpenCode, pi, T3 Code | — | — | ✓ | ✓ |
| Docker Engine i Compose | — | ✓ | — | ✓ |

W Base+ i Dev+ Docker działa z konta `root` w CT; `dev` nie należy do grupy `docker`.

## Alternatywnie: istniejący CT

Jeśli masz już CT z Debianem 13, możesz pominąć tworzenie kontenera i uruchomić w nim samo `setup.sh` jako `root`:

```bash
apt-get update && apt-get install -y curl && \
curl -fsSLo /tmp/setup.sh \
  https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/setup.sh && \
bash /tmp/setup.sh
```

Skrypt zapyta o profil. Wymaga klucza SSH w `/root/.ssh/authorized_keys`, który skopiuje użytkownikowi `dev`. Nie uruchamiaj go na hoście Proxmox.
