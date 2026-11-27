"""Ask Cube the golden questions and compare its answers with the expected ones.

The questions and expected answers live once, in
dbt/tests/nba/golden/nba_golden_questions.yml (Phase 5 of
plans/nba-staff-ae-project.md): dbt checks the marts against them, this script
checks Cube, and nao/scripts/write_golden_tests.py turns them into nao tests.
Each question's meta.cube.query runs as-is; meta.cube.answer says where each
expected value is read from (see the YAML's header).

Needs the Cube dev server (`task cube:dev`). Exits 1 if any answer differs.
Run with `task cube:golden`.
"""

import sys
from pathlib import Path

import yaml

from cube_api import CubeError, load

ROOT = Path(__file__).resolve().parents[2]
QUESTIONS = ROOT / "dbt" / "tests" / "nba" / "golden" / "nba_golden_questions.yml"


def _matches(row: dict, selector: dict) -> bool:
    return all(str(row.get(member)) == str(value) for member, value in selector.items())


def _pick(rows: list[dict], selector: dict | None) -> tuple[int, dict]:
    """1-based position and row: the first row, or the one row matching selector."""
    if selector is None:
        if not rows:
            raise LookupError("no rows")
        return 1, rows[0]
    hits = [(i, row) for i, row in enumerate(rows, start=1) if _matches(row, selector)]
    if len(hits) != 1:
        raise LookupError(f"{len(hits)} rows match {selector}")
    return hits[0]


def _answer(rows: list[dict], spec) -> object:
    if isinstance(spec, str):
        return _pick(rows, None)[1].get(spec)
    if "row_number" in spec:
        return _pick(rows, spec["row_number"])[0]
    return _pick(rows, spec.get("row"))[1].get(spec["member"])


def _passes(actual, expected, tolerance: float) -> bool:
    if actual is None:
        return False
    if isinstance(expected, str):
        return str(actual) == expected
    return abs(float(actual) - expected) <= tolerance


def check(question: dict) -> list[str]:
    """Each expected key whose Cube answer differs, as a message."""
    meta = question["config"]["meta"]
    tolerance = meta.get("tolerance", {})
    try:
        rows = load(meta["cube"]["query"])
    except CubeError as exc:
        return [str(exc)]
    problems = []
    for key, expected in meta["expected"].items():
        try:
            actual = _answer(rows, meta["cube"]["answer"][key])
        except (KeyError, LookupError) as exc:
            problems.append(f"{key}: can't read the answer ({exc})")
            continue
        if not _passes(actual, expected, tolerance.get(key, 0)):
            problems.append(f"{key}: Cube {actual}, expected {expected}")
    return problems


def main() -> None:
    questions = yaml.safe_load(QUESTIONS.read_text())["data_tests"]
    failed = 0
    for question in questions:
        problems = check(question)
        print(f"{'FAIL' if problems else 'ok  '} {question['name']}")
        for problem in problems:
            print(f"       {problem}")
        failed += bool(problems)
    print(f"\n{len(questions) - failed} of {len(questions)} golden questions answered correctly by Cube.")
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
