# Configuração do servidor
mkdir -p "$HOME/.fcc"

cat > "$HOME/.fcc/.env" <<EOF
HOST=0.0.0.0
PORT=8080
PROXY_AUTH_ENABLED=true
ANTHROPIC_AUTH_TOKEN=$FCC_AUTH_TOKEN
EOF

# Força as configurações no próprio processo.
export HOST=0.0.0.0
export PORT=8080
export PROXY_AUTH_ENABLED=true
export ANTHROPIC_AUTH_TOKEN="$FCC_AUTH_TOKEN"

echo "Host: $HOST"
echo "Porta: $PORT"
echo "Autenticação: ativada"

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

if ! command -v fcc-server >/dev/null 2>&1; then
    echo "ERRO: fcc-server não encontrado no PATH."
    exit 1
fi

exec fcc-server
