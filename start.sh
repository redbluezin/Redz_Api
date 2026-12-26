
#!/bin/sh
set -eu

REPO="Alishahryar1/free-claude-code"
BASE="https://raw.githubusercontent.com/$REPO"

# Autenticação obrigatória
if [ -z "${FCC_AUTH_TOKEN:-}" ]; then
    echo "ERRO: configure FCC_AUTH_TOKEN na Railway."
    exit 1
fi

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# Diretório de configuração
mkdir -p "$HOME/.fcc"

ENV_FILE="$HOME/.fcc/.env"
TMP_ENV="$(mktemp)"

# Preserva configurações anteriores, removendo as que serão atualizadas.
if [ -f "$ENV_FILE" ]; then
    sed -E \
        '/^(HOST|PORT|PROXY_AUTH_ENABLED|ANTHROPIC_AUTH_TOKEN)=/d' \
        "$ENV_FILE" > "$TMP_ENV"
fi

{
    cat "$TMP_ENV"
    echo "HOST=0.0.0.0"
    echo "PORT=${PORT:-8080}"
    echo "PROXY_AUTH_ENABLED=true"
    echo "ANTHROPIC_AUTH_TOKEN=$FCC_AUTH_TOKEN"
} > "$ENV_FILE"

rm -f "$TMP_ENV"

# Instala somente se necessário.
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

    trap 'rm -f "$INSTALLER" "$INSTALLER.new"' EXIT

    echo "Baixando FCC $VERSION..."

    curl -fsSL \
        "$BASE/v$VERSION/scripts/install.sh" \
        -o "$INSTALLER"

    # Desativa instalações de agentes opcionais.
    sed -E \
        -e 's/^install_pi=1$/install_pi=0/' \
        -e 's/^install_opencode=1$/install_opencode=0/' \
        -e 's/^install_hermes=1$/install_hermes=0/' \
        -e 's/^install_dsh=1$/install_dsh=0/' \
        -e 's/^install_grok=1$/install_grok=0/' \
        -e 's/^install_muse=1$/install_muse=0/' \
        -e 's/^install_aider=1$/install_aider=0/' \
        -e 's/^install_agy=1$/install_agy=0/' \
        "$INSTALLER" > "$INSTALLER.new"

    mv "$INSTALLER.new" "$INSTALLER"

    if grep -q '^install_pi=1$' "$INSTALLER"; then
        echo "ERRO: não foi possível desativar o Pi."
        exit 1
    fi

    echo "Instalando FCC..."

    FCC_INSTALL_VERSION="$VERSION" \
    _FCC_INSTALLER_RELEASE="$VERSION" \
    sh "$INSTALLER"

    rm -f "$INSTALLER"
    trap - EXIT
fi

# Atualiza PATH
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# Verifica instalação
if ! command -v fcc-server >/dev/null 2>&1; then
    echo "ERRO: fcc-server não foi encontrado."
    exit 1
fi

echo "================================"
echo "FCC instalado e configurado!"
echo "Host: 0.0.0.0"
echo "Porta: ${PORT:-8080}"
echo "Autenticação: ativada"
echo "================================"

echo "Iniciando FCC..."

exec fcc-server
