#!/bin/sh
# Free Claude Code (FCC) - instalador idempotente para Linux/Ubuntu (incluindo Ubuntu no proot do Termux)
set -eu

REPO="https://raw.githubusercontent.com/Alishahryar1/free-claude-code/main/scripts/install.sh"
FCC_DIR="${HOME}/.fcc"

# Caminhos comuns usados pelo instalador oficial.
PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.opencode/bin:$PATH"
export PATH

say() { printf '\n[FCC] %s\n' "$*"; }
die() { printf '\n[FCC] ERRO: %s\n' "$*" >&2; exit 1; }

# O instalador oficial é voltado a macOS/Linux. No Android, use-o dentro do Ubuntu
# do proot-distro, não diretamente no ambiente Termux.
if [ -r /etc/os-release ]; then
    . /etc/os-release
    case "${ID:-}:${ID_LIKE:-}" in
        *termux*) die "Execute este script dentro do Ubuntu (proot-distro), não no Termux nativo." ;;
    esac
fi

command -v curl >/dev/null 2>&1 || {
    say "Instalando curl e certificados..."
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update
        apt-get install -y curl ca-certificates
    else
        die "curl não encontrado. Instale curl e ca-certificates e tente novamente."
    fi
}

# Se o FCC já estiver instalado, não baixa nem executa o instalador novamente.
if ! command -v fcc-server >/dev/null 2>&1; then
    say "FCC ainda não está instalado. Baixando o instalador oficial..."

    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT HUP INT TERM
    curl -fL --retry 3 "$REPO" -o "$tmp" || die "Não foi possível baixar o instalador oficial."
    [ -s "$tmp" ] || die "O instalador baixado está vazio."

    say "Iniciando instalação oficial. Se aparecer uma seleção, escolha ao menos um agente."
    sh "$tmp" || die "O instalador oficial terminou com erro."

    rm -f "$tmp"
    trap - EXIT HUP INT TERM

    # Atualiza PATH no processo atual após a instalação.
    PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.opencode/bin:$PATH"
    export PATH
fi

command -v fcc-server >/dev/null 2>&1 || die "Instalação terminou, mas fcc-server não foi encontrado no PATH."

# Se a interface já responde, não tenta subir uma segunda instância.
if curl -fsS --max-time 2 http://127.0.0.1:8082/admin >/dev/null 2>&1; then
    say "O FCC já parece estar em execução em http://127.0.0.1:8082/admin"
    exit 0
fi

say "FCC instalado. Abrindo o servidor..."
say "A interface administrativa normalmente fica em http://127.0.0.1:8082/admin"
say "Deixe este terminal aberto. Use Ctrl+C para parar o servidor."

exec fcc-server
