#!/bin/sh
set -eu

REPO="Alishahryar1/free-claude-code"
BASE="https://raw.githubusercontent.com/$REPO"

# 1. Verifica a autenticação
if [ -z "${FCC_AUTH_TOKEN:-}" ]; then
    echo "ERRO: configure FCC_AUTH_TOKEN nas variáveis da Railway."
    exit 1
fi

# 2. Prepara o PATH antes de procurar ou instalar o FCC
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# 3. Instala o FCC caso ainda não esteja instalado
if ! command -v fcc-server >/dev/null 2>&1; then
    echo "FCC não encontrado. Iniciando instalação..."

    echo "Buscando versão mais recente..."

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

    # Desativa agentes opcionais que não serão utilizados.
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

    echo "Instalando FCC $VERSION..."

    FCC_INSTALL_VERSION="$VERSION" \
    _FCC_INSTALLER_RELEASE="$VERSION" \
    sh "$INSTALLER"

    rm -f "$INSTALLER"
    trap - EXIT
else
    echo "FCC já está instalado."
fi

# 4. Recupera o PATH após a instalação
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# 5. Confere se o executável realmente existe
if ! command -v fcc-server >/dev/null 2>&1; then
    echo "ERRO: FCC foi instalado, mas fcc-server não foi encontrado."
    echo "PATH atual: $PATH"
    echo "Conteúdo de ~/.local/bin:"
    ls -la "$HOME/.local/bin" || true
    exit 1
fi

echo "FCC encontrado em: $(command -v fcc-server)"

# 6. Configura o servidor DEPOIS da instalação
mkdir -p "$HOME/.fcc"

cat > "$HOME/.fcc/.env" <<EOF
HOST=0.0.0.0
PORT=8080
PROXY_AUTH_ENABLED=true
ANTHROPIC_AUTH_TOKEN=$FCC_AUTH_TOKEN
EOF

# 7. Força as configurações no processo
export HOST=0.0.0.0
export PORT=8080
export PROXY_AUTH_ENABLED=true
export ANTHROPIC_AUTH_TOKEN="$FCC_AUTH_TOKEN"

echo "================================"
echo "FCC instalado e configurado!"
echo "Host: $HOST"
echo "Porta: $PORT"
echo "Autenticação: ativada"
echo "Executável: $(command -v fcc-server)"
echo "================================"

# 8. Inicia o servidor
echo "Iniciando FCC..."

exec fcc-server
