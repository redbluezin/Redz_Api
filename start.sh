#!/bin/sh
set -eu

REPO="Alishahryar1/free-claude-code"
BASE="https://raw.githubusercontent.com/$REPO"

# ==========================================
# 1. VERIFICAR CONFIGURAÇÕES
# ==========================================

if [ -z "${FCC_AUTH_TOKEN:-}" ]; then
    echo "ERRO: configure FCC_AUTH_TOKEN na Railway."
    exit 1
fi

export FCC_AUTH_TOKEN
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# ==========================================
# 2. INSTALAR FCC
# ==========================================

if ! command -v fcc-server >/dev/null 2>&1; then
    echo "FCC não encontrado. Iniciando instalação..."

    VERSION=$(curl -fsSL \
        "https://api.github.com/repos/$REPO/releases/latest" |
        sed -n 's/.*"tag_name":[[:space:]]*"v\([^"]*\)".*/\1/p' |
        head -n 1)

    if [ -z "$VERSION" ]; then
        echo "ERRO: não foi possível encontrar a versão do FCC."
        exit 1
    fi

    INSTALLER="$(mktemp)"
    trap 'rm -f "$INSTALLER" "$INSTALLER.new"' EXIT

    curl -fsSL "$BASE/v$VERSION/scripts/install.sh" \
        -o "$INSTALLER"

    # Desativar instalações desnecessárias.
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
        echo "ERRO: não foi possível desativar a instalação do Pi."
        exit 1
    fi

    echo "Instalando FCC versão $VERSION..."

    FCC_INSTALL_VERSION="$VERSION" \
    _FCC_INSTALLER_RELEASE="$VERSION" \
    sh "$INSTALLER"

    rm -f "$INSTALLER"
    trap - EXIT
else
    echo "FCC já está instalado."
fi

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

if ! command -v fcc-server >/dev/null 2>&1; then
    echo "ERRO: fcc-server não foi encontrado após a instalação."
    exit 1
fi

# ==========================================
# 3. CONFIGURAR FCC
# ==========================================

mkdir -p "$HOME/.fcc"
umask 077

cat > "$HOME/.fcc/.env" <<EOF
HOST=0.0.0.0
PORT=8080
PROXY_AUTH_ENABLED=true
ANTHROPIC_AUTH_TOKEN=$FCC_AUTH_TOKEN
EOF

export HOST=0.0.0.0
export PORT=8080
export PROXY_AUTH_ENABLED=true
export ANTHROPIC_AUTH_TOKEN="$FCC_AUTH_TOKEN"

# ==========================================
# 4. LOCALIZAR SEGURANÇA DO ADMIN
# ==========================================

ADMIN_SECURITY="$(find "$HOME/.local" -type f \
    -path '*/free_claude_code/api/admin_security.py' \
    -print -quit 2>/dev/null)"

if [ -z "$ADMIN_SECURITY" ]; then
    echo "ERRO: não foi possível localizar admin_security.py."
    exit 1
fi

echo "Arquivo de segurança encontrado."

# ==========================================
# 5. APLICAR AUTENTICAÇÃO NO ADMIN
# ==========================================

python3 - "$ADMIN_SECURITY" <<'PY'
import sys
import re
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()

if "FCC_ADMIN_BASIC_AUTH_PATCH" in source:
    print("Autenticação do Admin já aplicada.")
    raise SystemExit(0)

if "import ipaddress" not in source:
    raise SystemExit("ERRO: estrutura inesperada em admin_security.py.")

if "from urllib.parse import urlsplit" not in source:
    raise SystemExit("ERRO: import urlsplit não encontrado.")

source = source.replace(
    "import ipaddress",
    "import base64\n"
    "import binascii\n"
    "import ipaddress\n"
    "import os\n"
    "import secrets",
    1
)

pattern = re.compile(
    r"(?ms)^def require_loopback_admin\(request: Request\) -> None:\n"
    r".*?(?=^def |\Z)"
)

replacement = '''# FCC_ADMIN_BASIC_AUTH_PATCH
def require_loopback_admin(request: Request) -> None:
    """Require FCC_AUTH_TOKEN for remote Admin access."""

    expected = os.environ.get("FCC_AUTH_TOKEN", "")

    if not expected:
        raise HTTPException(
            status_code=503,
            detail="Admin authentication is not configured"
        )

    # Verificar origem para proteger contra requisições externas.
    host = request.headers.get("host", "").lower()
    origin = request.headers.get("origin")

    if origin:
        try:
            parsed = urlsplit(origin)
            _ = parsed.port

            if (
                parsed.scheme not in {"http", "https"}
                or parsed.username is not None
                or parsed.password is not None
                or parsed.netloc.lower() != host
                or parsed.path != ""
                or parsed.query != ""
                or parsed.fragment != ""
            ):
                raise ValueError("Origin mismatch")

        except ValueError:
            raise HTTPException(
                status_code=403,
                detail="Invalid Admin origin"
            )

    authorization = request.headers.get("authorization", "")
    scheme, separator, encoded = authorization.partition(" ")

    if not separator or scheme.lower() != "basic":
        raise HTTPException(
            status_code=401,
            detail="Admin authentication required",
            headers={
                "WWW-Authenticate": 'Basic realm="FCC Admin"'
            }
        )

    try:
        decoded = base64.b64decode(
            encoded,
            validate=True
        ).decode("utf-8")

        _, colon, password = decoded.partition(":")

    except (binascii.Error, UnicodeDecodeError):
        colon = ""
        password = ""

    if not colon or not secrets.compare_digest(password, expected):
        raise HTTPException(
            status_code=401,
            detail="Invalid Admin credentials",
            headers={
                "WWW-Authenticate": 'Basic realm="FCC Admin"'
            }
        )
'''

source, count = pattern.subn(
    replacement,
    source,
    count=1
)

if count != 1:
    raise SystemExit(
        "ERRO: não foi possível localizar a função de segurança esperada."
    )

backup = path.with_suffix(path.suffix + ".bak")

if not backup.exists():
    backup.write_text(path.read_text())

path.write_text(source)

print("Autenticação do Admin aplicada com sucesso!")
PY

# ==========================================
# 6. INICIAR SERVIDOR
# ==========================================

echo ""
echo "========================================"
echo "          FCC CONFIGURADO"
echo "========================================"
echo "Host: 0.0.0.0"
echo "Porta: 8080"
echo "API Auth: ativada"
echo "Admin Auth: ativada"
echo "========================================"
echo ""
echo "Iniciando FCC..."

exec fcc-server
