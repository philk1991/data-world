"""Readers of the NBA marts that keep a copy of what the marts say, refreshed
after the NBA dbt build so they can't lag it: nao's context (what `task nao:sync`
does) and the field guide's embedded samples (`task docs:nba-guide`). Plus an
asset check that asks Cube the golden questions (Phase 5 of
plans/nba-staff-ae-project.md); dbt checks the same answers on the marts.
"""

import os
import subprocess
import sys
from pathlib import Path

from dagster import (
    AssetCheckResult,
    AssetCheckSeverity,
    AssetExecutionContext,
    AssetKey,
    MaterializeResult,
    asset,
    asset_check,
)

from dagster_data_world.assets.dbt_assets import all_dbt_assets
from dagster_data_world.constants import DATA_INGESTION_DIR, DBT_PROJECT_DIR, PROJECT_ROOT

NAO_DIR = PROJECT_ROOT / "nao"
CUBE_SCRIPTS_DIR = PROJECT_ROOT / "cube" / "scripts"
FIELD_GUIDE = PROJECT_ROOT / "docs" / "nba-metrics-field-guide" / "refresh_data.py"
VENV_BIN = Path(sys.executable).parent


def _nba_mart_keys() -> list[AssetKey]:
    """Every NBA mart's asset key (marts/nba_*), as the dbt assets define them."""
    return sorted(key for key in all_dbt_assets.keys if key.path[0] == "marts" and key.path[-1].startswith("nba_"))


def _run(context: AssetExecutionContext, args: list[str], cwd: Path, **env: str) -> None:
    context.log.info(f"$ {' '.join(args)}  (in {cwd.relative_to(PROJECT_ROOT)})")
    result = subprocess.run(args, cwd=cwd, env={**os.environ, **env}, capture_output=True, text=True)
    if result.stdout:
        context.log.info(result.stdout[-4000:])
    if result.returncode != 0:
        raise RuntimeError(f"{args[0]} exited {result.returncode}:\n{result.stderr[-4000:]}")


NBA_MARTS = _nba_mart_keys()


@asset(group_name="nba_downstream", kinds={"python"}, deps=NBA_MARTS)
def nao_nba_context(context: AssetExecutionContext) -> MaterializeResult:
    """nao's file context: schema docs, column descriptions, the generated parts of
    RULES.md and docs/nba/nba_marts.md (`task nao:sync`). Without `task cube:dev`
    running, the Cube views section of RULES.md keeps its previous content."""
    _run(context, [str(VENV_BIN / "dbt"), "parse", "--profiles-dir", "."], DBT_PROJECT_DIR)
    _run(context, [str(VENV_BIN / "nao"), "sync"], NAO_DIR, POSTHOG_DISABLED="true")
    _run(context, [sys.executable, "scripts/enrich_context.py"], NAO_DIR)
    return MaterializeResult()


@asset(group_name="nba_downstream", kinds={"python"}, deps=NBA_MARTS)
def nba_metrics_field_guide(context: AssetExecutionContext) -> MaterializeResult:
    """Sample rows and column profiles embedded in docs/nba-metrics-field-guide/index.html
    (`task docs:nba-guide`). The page's prose is hand-written and not refreshed."""
    _run(context, [sys.executable, str(FIELD_GUIDE)], DATA_INGESTION_DIR, PYTHONPATH=str(DATA_INGESTION_DIR))
    return MaterializeResult()


@asset_check(asset=nao_nba_context, description=(
    "Cube gives the expected answer to every golden question "
    "(dbt/tests/nba/golden/nba_golden_questions.yml). nao answers metric questions "
    "through Cube, so its context is only as good as Cube's answers. Warns, rather "
    "than fails, when the Cube dev server isn't running."))
def cube_answers_golden_questions() -> AssetCheckResult:
    if str(CUBE_SCRIPTS_DIR) not in sys.path:
        sys.path.insert(0, str(CUBE_SCRIPTS_DIR))
    import yaml
    from check_golden import QUESTIONS, check
    from cube_api import CubeError, load

    try:
        load({"measures": ["league_season.count"]}, timeout=30)
    except CubeError as exc:
        return AssetCheckResult(passed=False, severity=AssetCheckSeverity.WARN,
                                metadata={"skipped": f"Cube isn't answering: {exc}"})
    questions = yaml.safe_load(QUESTIONS.read_text())["data_tests"]
    failures = {q["name"]: problems for q in questions if (problems := check(q))}
    return AssetCheckResult(
        passed=not failures,
        metadata={"questions": len(questions), "failed": len(failures),
                  "failures": "\n".join(f"{name}: {'; '.join(p)}" for name, p in failures.items()) or "none"},
    )
