# Debian 13 CT sandbox

Prosty kreator do uruchomienia **wewnątrz świeżego kontenera Debian 13 (Trixie) na Proxmox**, jako `root`. Najpierw wykonuje `apt-get update` i `apt-get upgrade`, potem instaluje wybrany profil i pokazuje podsumowanie. Można uruchomić go ponownie po przerwaniu.

## Uruchomienie

Po opublikowaniu repozytorium na GitHubie zamień `TWOJ_LOGIN` w poniższej komendzie na nazwę właściciela repozytorium (oraz `main`, jeżeli używasz innej gałęzi):

```bash
apt-get update && apt-get install -y curl && curl -fsSLo /tmp/prepare-debian-sandbox.sh https://raw.githubusercontent.com/TWOJ_LOGIN/prepare-debian-sandbox/main/setup.sh && bash /tmp/prepare-debian-sandbox.sh
```

Uruchom w konsoli CT jako `root`. Skrypt zapyta o profil, Dockera, uprawnienia grupy `docker` i potwierdzenie. Możesz też pobrać plik, przeczytać go i dopiero potem uruchomić. Wymaga dostępu do repozytoriów Debiana, a dla profilu Dev także do GitHub, Node.js, npm i Anthropic. Logowanie do Codex/Claude wykonujesz później jako `dev`.

Automatycznie, na przykład przez konsolę Proxmox:

```bash
bash setup.sh --profile dev --docker no --yes
```

W tym trybie nowe konto `dev` pozostaje bez hasła; ustaw je później przez `passwd dev` lub dodaj klucz SSH. Dostępne opcje: `--profile base|dev`, `--docker yes|no`, `--docker-group yes|no`, `--yes`.

## Profile

| Narzędzie | Base | Dev |
| --- | :---: | :---: |
| Aktualizacja Debiana 13, Git, Git LFS | ✓ | ✓ |
| Klient i serwer SSH, curl, wget | ✓ | ✓ |
| htop, btop, tmux, nano, vim | ✓ | ✓ |
| jq, ripgrep, fd (`fdfind`), tree | ✓ | ✓ |
| `ip`, `ping`, `dig`, `nc`, `traceroute` | ✓ | ✓ |
| Konto `dev` z dostępem `sudo` | ✓ | ✓ |
| NVM, najnowszy Node.js LTS, npm, npx, pnpm | — | ✓ |
| Python, pip, venv, pipx, uv | — | ✓ |
| GCC, G++, Make, CMake | — | ✓ |
| Codex CLI, Claude Code CLI | — | ✓ |
| Docker Engine i Compose | opcjonalnie | opcjonalnie |

NVM, Node, globalne pakiety npm, uv i Claude są instalowane dla użytkownika `dev`. Po instalacji otwórz nową sesję `dev`, np. `su - dev`. Instalacja NVM używa wersji `v0.40.8`; Node jest wybierany jako bieżący LTS w chwili uruchomienia.

Docker pochodzi z [oficjalnego repozytorium Docker](https://docs.docker.com/engine/install/debian/). Grupa `docker` jest osobnym wyborem, ponieważ daje użytkownikowi uprawnienia równoważne rootowi **wewnątrz CT**. Docker w kontenerze Proxmox może wymagać włączenia `nesting` w ustawieniach CT po stronie hosta; kreator tego nie zmienia. Jeśli demon nie wystartuje, wynik pojawi się w podsumowaniu. Skrypt nie usuwa automatycznie istniejących pakietów Docker/containerd, które kolidują z oficjalnym repozytorium.

Źródła instalacji: [NVM](https://github.com/nvm-sh/nvm), [uv](https://docs.astral.sh/uv/getting-started/installation/), [Codex](https://github.com/openai/codex), [Claude Code](https://code.claude.com/docs/en/overview), [Docker](https://docs.docker.com/engine/install/debian/).
