# Debian 13 sandbox dla Proxmox CT

Uruchom jako `root` w czystym kontenerze Debian 13:

```bash
apt-get update && apt-get install -y curl && \
curl -fsSLo /tmp/setup.sh \
  https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/setup.sh && \
bash /tmp/setup.sh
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
