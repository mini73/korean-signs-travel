"""D01 trace integrity; this does not execute product acceptance tests."""

import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def validate_trace(trace, required, acceptance):
    errors = []
    requirements = trace["requirements"]
    cases = trace["acceptance"]
    ids = [row["id"] for row in requirements]
    ac_ids = [row["id"] for row in cases]
    test_ids = [row["testID"] for row in cases]
    if set(ids) != required or len(ids) != len(set(ids)):
        errors.append("Requirement IDs are missing, unknown or duplicated")
    if set(ac_ids) != acceptance or len(ac_ids) != len(set(ac_ids)):
        errors.append("Acceptance IDs are missing, unknown or duplicated")
    if len(test_ids) != len(set(test_ids)):
        errors.append("Duplicate test IDs")
    for row in requirements:
        if not row["screens"] or not row["tests"] or not set(row["tests"]) <= set(test_ids):
            errors.append(f"{row['id']}: missing screen/test or unknown test")
    if any(row["status"] not in {"planned", "policy-pending", "html-only"} for row in cases):
        errors.append("D01 mapping must not claim unperformed acceptance passed")
    return errors


def main():
    srs = (ROOT / "PRD-SRS.md").read_text()
    trace = json.loads((ROOT / "contracts/traceability.json").read_text())
    required = set(re.findall(r"\b(?:L|Q|P|U|N|DD|D|T|R|O|B|UX)-\d{2}\b", srs))
    acceptance = set(re.findall(r"\bAC-\d{2}\b", srs))
    errors = validate_trace(trace, required, acceptance)
    baseline = json.loads((ROOT / "contracts/baseline.json").read_text())
    for name, digest in baseline["sha256"].items():
        path = ROOT / name
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            errors.append(f"Baseline changed or missing: {name}")
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"PASS: {len(required)} requirements, {len(acceptance)} acceptance mappings; baseline hashes match")
    print("Product acceptance tests remain unperformed")


if __name__ == "__main__":
    main()
