"""Export the API contract without starting HTTP or opening connection pools."""

import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src" / "server"))
from app.main import app  # noqa: E402

if __name__ == "__main__":
    target = ROOT / "docs" / "openapi.json"
    target.write_text(json.dumps(app.openapi(), ensure_ascii=False, indent=2) + "\n")
    print(f"Exported {len(app.openapi()['paths'])} paths to {target}")
