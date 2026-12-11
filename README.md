# Debian 13 sandbox dla Proxmox CT

Uruchom jako `root` w czystym kontenerze Debian 13:

```bash
apt-get update && apt-get install -y curl && curl -fsSLo /tmp/setup.sh https://raw.githubusercontent.com/lukaszradziak/prepare-debian-sandbox/main/setup.sh && bash /tmp/setup.sh
```

Kreator zapyta o profil **Base** lub **Dev** oraz opcjonalnego Dockera. Na początku aktualizuje system, a na końcu pokazuje podsumowanie.

## Co instaluje

- **Base:** Git, Git LFS, SSH, curl, wget, htop, btop, tmux, nano, vim, jq, ripgrep, `fdfind`, tree, narzędzia sieciowe i użytkownik `dev`.
- **Dev:** wszystko z Base oraz NVM, najnowszy Node.js LTS, npm, npx, pnpm, Python, pip, venv, pipx, uv, GCC, G++, Make, CMake, Codex CLI i Claude Code CLI.
- **Opcjonalnie:** Docker Engine i Compose.
