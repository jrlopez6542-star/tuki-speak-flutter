#!/usr/bin/env python3
"""Chequeo F2-T50: el google-services.json del flavor compilado debe
tener el project_id esperado (dev -> tuki-speak-dev, prod -> tuki-speak).

Uso: python3 tools/check_project_id.py [--flavor dev|prod]
Sale 0 si coincide; 1 si no existe el archivo, el JSON es inválido o
el project_id difiere. Es puerta de CI: el build no empaqueta si falla.
"""

import argparse
import json
import sys
from pathlib import Path

EXPECTED = {"dev": "tuki-speak-dev", "prod": "tuki-speak"}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--flavor", choices=("dev", "prod"), default="dev")
    args = parser.parse_args()
    path = Path(f"android/app/src/{args.flavor}/google-services.json")
    if not path.is_file():
        print(f"F2-T50 FALLO: no existe {path}")
        return 1
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"F2-T50 FALLO: {path} no es JSON válido: {exc}")
        return 1
    project_id = data.get("project_info", {}).get("project_id")
    expected = EXPECTED[args.flavor]
    if project_id != expected:
        print(
            f"F2-T50 FALLO: flavor {args.flavor} tiene "
            f"project_id={project_id!r}, se esperaba {expected!r}"
        )
        return 1
    print(f"F2-T50 OK: flavor {args.flavor} -> project_id {project_id}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
