#!/bin/sh
# Run every compatibility case and require all four to pass.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ -n "${COMPAT_PYTHON:-}" ]; then
    PYTHON_BIN="$COMPAT_PYTHON"
elif [ -x "$ROOT/.venv/bin/python" ]; then
    PYTHON_BIN="$ROOT/.venv/bin/python"
elif [ -x "$ROOT/.venv39/bin/python" ]; then
    PYTHON_BIN="$ROOT/.venv39/bin/python"
else
    PYTHON_BIN=$(command -v python3 || command -v python || true)
    if [ -z "$PYTHON_BIN" ]; then
        echo "No Python executable found; run scripts/bootstrap.sh first." >&2
        exit 2
    fi
fi
exec "$PYTHON_BIN" "$ROOT/run_compat.py" --strict "$@"
