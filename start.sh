#!/bin/sh
set -eu

REPO="Alishahryar1/free-claude-code"
BASE="https://raw.githubusercontent.com/$REPO"

# Token obrigatório para não deixar sua API pública sem proteção.
if [ -z "${FCC_AUTH_TOKEN:-}" ]; then
    echo "ERRO: configure FCC_AUTH_TOKEN nas variáveis da Railway."
    exit 1
fi

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# Configura o servidor para aceitar conexões externas com autenticação.
mkdir -p "$HOME/.fcc"

ENV_FILE="$HOME/.fcc/.env"
TMP_ENV="$(mktemp)"

if [ -f "$ENV_FILE" ]; then
    sed -E '/^(HOST|PORT|PROXY_AUTH_ENABLED|ANTHROPIC_AUTH_TOKEN)=/d' \
        "$ENV_FILE" > "$TMP_ENV"
fi

{
    cat "$TMP_ENV"
    echo "HOST=0.0.0.0"
    echo "PORT=${PORT:-8082}"
    echo "PROXY_AUTH_ENABLED=true"
    echo "ANTHROPIC_AUTH_TOKEN=$FCC_AUTH_TOKEN"
} > "$ENV_FILE"

rm -f "$TMP_ENV"

# Instala somente se ainda não existir.
if ! command -v fcc-server >/dev/null 2>&1; then

    echo "Buscando versão mais recente do FCC..."

    VERSION=$(curl -fsSL \
        "https://api.github.com/repos/$REPO/releases/latest" |
        sed -n 's/.*"tag_name":[[:space:]]*"v\([^"]*\)".*/\1/p' |
        head -n 1)

    if [ -z "$VERSION" ]; then
        echo "ERRO: não foi possível encontrar a versão."
        exit 1
    fi

    INSTALLER="$(mktemp)"

    echo "Baixando FCC $VERSION..."

    curl -fsSL \
        "$BASE/v$VERSION/scripts/install.sh" \
        -o "$INSTALLER"

    # Desativa agentes opcionais e exclui completamente o Pi.
    sed -E \
        -e 's/^install_claude=1$/install_claude=1/' \
        -e 's/^install_codex=1$/install_codex=1/' \
        -e 's/^install_pi=1$/install_pi=0/' \
        -e 's/^install_opencode=1$/install_opencode=0/' \
        -e 's/^install_cline=1$/install_cline=0/' \
        -e 's/^install_hermes=1$/install_hermes=0/' \
        -e 's/^install_dsh=1$/install_dsh=0/' \
        -e 's/^install_grok=1$/install_grok=0/' \
        -e 's/^install_muse=1$/install_muse=0/' \
        -e 's/^install_aider=1$/install_aider=0/' \
        -e 's/^install_agy=1$/install_agy=0/' \
        "$INSTALLER" > "$INSTALLER.new"

    mv "$INSTALLER.new" "$INSTALLER"

    # Confere se o Pi realmente foi desativado.
    if grep -q '^install_pi=1$' "$INSTALLER"; then
        echo "ERRO: não foi possível desativar o Pi."
        exit 1
    fi

    echo "Instalando FCC sem Pi..."

    FCC_INSTALL_VERSION="$VERSION" \
    _FCC_INSTALLER_RELEASE="$VERSION" \
    sh "$INSTALLER"

    rm -f "$INSTALLER"
fi

# Atualiza o PATH após a instalação.
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

if ! command -v fcc-server >/dev/null 2>&1; then
    echo "ERRO: fcc-server não foi encontrado."
    exit 1
fi

echo "Iniciando FCC..."

exec fcc-server
