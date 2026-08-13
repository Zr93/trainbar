#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

for private_dir in windows .tools artifacts; do
    if [[ -e "$private_dir" ]]; then
        echo "Public release contains internal directory: $private_dir" >&2
        exit 1
    fi
done

# Public fixtures must not contain an absolute home or cloud-storage path.
PRIVATE_PATTERN="/Users/|/home/[^/]+/|Library/CloudStorage|OneDrive|Dropbox|Google Drive"
SECRET_PATTERN="BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|api[_-]?key[[:space:]]*[:=][[:space:]]*[^[:space:]]+|password[[:space:]]*[:=][[:space:]]*[^[:space:]]+|secret[[:space:]]*[:=][[:space:]]*[^[:space:]]+"

RG_EXCLUDES=(
    --glob '!.git/**'
    --glob '!.build/**'
    --glob '!dist/**'
    --glob '!develop/**/.venv*/**'
    --glob '!develop/**/results/**'
    --glob '!scripts/audit_public_release.sh'
)

if rg -n --hidden "${RG_EXCLUDES[@]}" -i "$PRIVATE_PATTERN" .; then
    echo "Private path, username, or internal project reference found." >&2
    exit 1
fi

if rg -n --hidden "${RG_EXCLUDES[@]}" -i "$SECRET_PATTERN" .; then
    echo "Possible embedded credential found." >&2
    exit 1
fi

if find . -type f \( -name '*.p12' -o -name '*.mobileprovision' -o -name '*.pem' -o -name '*.key' \) \
    -not -path './.git/*' | grep -q .; then
    echo "Signing or private-key material found." >&2
    exit 1
fi

echo "public-release audit passed"
