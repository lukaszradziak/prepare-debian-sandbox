# Debian 13 sandbox dla Proxmox CT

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

Kreator zapyta tylko o profil **Base** lub **Dev** i krótko pokaże różnicę. Na początku aktualizuje system, a na końcu pokazuje podsumowanie.

## Co instaluje

| Oprogramowanie | Base | Dev |
| --- | :---: | :---: |
| Debian 13: aktualizacja systemu | ✓ | ✓ |
| Git, Git LFS, SSH, curl, wget | ✓ | ✓ |
| htop, btop, tmux, nano, vim | ✓ | ✓ |
| jq, ripgrep, `fdfind`, tree | ✓ | ✓ |
| Narzędzia sieciowe, użytkownik `dev` | ✓ | ✓ |
| NVM, Node.js LTS, npm, npx, pnpm | — | ✓ |
| Python, pip, venv, pipx, uv | — | ✓ |
| GCC, G++, Make, CMake | — | ✓ |
| Codex CLI, Claude Code CLI | — | ✓ |
| Docker Engine i Compose | — | ✓ |

W profilu Dev użytkownik `dev` jest dodawany do grupy `docker` (uprawnienia równoważne rootowi wewnątrz CT). Docker może wymagać włączenia `nesting` w ustawieniach kontenera Proxmox.
