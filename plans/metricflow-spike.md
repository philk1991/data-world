# MetricFlow spike (project Phase 7)

Status: done 27 Nov 2026, time-boxed. Throwaway venv and a scratch copy of `dbt/`; nothing in the repo changed apart from this file.

Question: if Cube were ever dropped, could MetricFlow (through nao's `execute_semantic_query`) be the metrics layer instead (option C in `plans/nba-staff-ae-project.md`, Part 2.2)?

## Versions

- `nao-core[semantic-layer]==0.3.31` brings **MetricFlow 0.213.0**. It vendors its own interfaces (`metricflow_semantic_interfaces`, `metricflow_semantics`), so there's no separate `dbt-semantic-interfaces` package, and it doesn't depend on dbt-core. `sqlglot` 30.35.0.
- dbt-oss 2.0.8, DuckDB 1.5.5 (the shared `.venv`, used read-only).
- No `mf` CLI is installed: that ships in `dbt-metricflow`, which needs dbt-core 1.x and an adapter, so it can't run beside dbt-oss. nao doesn't need it, because it uses MetricFlow only as a SQL compiler (`nao_core/semantic_layer/metricflow.py`) and runs the SQL on its own database connection.

## Findings

1. **dbt-oss reads only the new semantic YAML.** The legacy top-level `semantic_models:` / `metrics:` blocks are ignored, with `[warning] [SemanticModelDeprecated (dbt1157)]: The package 'spotify' defines semantic models and metrics using the legacy YAML. Please migrate to the new YAML to use the semantic layer with dbt.` No semantic models land in `manifest.json` and no `semantic_manifest.json` is written.
2. **The new YAML works.** It goes on the model's existing entry: `semantic_model: {enabled: true}`, `agg_time_dimension`, `entity:` / `dimension:` on columns, `derived_semantics:` for computed entities and dimensions, and `metrics:` under the model, with `simple` (`agg`, `expr`) and `ratio` (`numerator`, `denominator`). There's also a `time_spine:` model config. `dbt parse` then writes `target/semantic_manifest.json` (1 semantic model, 4 metrics, the time spine).
3. **MetricFlow 0.213 loads dbt-oss's manifest unchanged.** `parse_manifest_from_dbt_generated_manifest` accepts it, even though dbt-oss stamps `dsi_package_version` 0.0.0. Today's real (empty) manifest loads too.
4. **Three golden questions compile and give the right answers.** I compiled them through nao's own `MetricFlowSemanticLayer.compile` (dialect `duckdb`) and ran the SQL on `connect_lake(read_only=True)`:

   | Question | MetricFlow | Golden |
   |---|---|---|
   | Kareem Abdul-Jabbar, regular-season career points | 38,387 | 38,387 |
   | Luka Doncic 2025-26: games, PPG | 64, 33.484 | 64, 33.5 |
   | Stephen Curry 2015-16 threes | 402 | 402 |

   The compiled SQL names tables `"lake"."marts".<table>` (database `lake` from the catalog), which resolves on the lake attach as it is. The ratio metric compiles to `SUM(points) / NULLIF(SUM(games), 0)`, which is the same sum-over-sum rule as Cube.
5. **nao can't run it against the lake today.** nao maps database types to MetricFlow dialects, and `ducklake` isn't in the map: `The semantic layer cannot compile SQL for `ducklake` databases. Supported types: athena, bigquery, databricks, duckdb, motherduck, postgres, redshift, snowflake, trino.` The SQL MetricFlow writes is plain DuckDB SQL that runs on the lake (finding 4), so a one-line upstream change (`"ducklake": "duckdb"` in `METRICFLOW_DIALECTS`) would fix it. Until then, `execute_semantic_query` fails for this project's only database.
6. **Cube can't import dbt semantic models directly.** Its dbt integration (`cube_dbt`) builds cubes from `manifest.json` models and columns, not from MetricFlow definitions. Since CLI 1.8.3, Cube imports and exports Apache Ossie files (`cube ossie`, changelog 16 Oct 2026). dbt documents Ossie semantic models too, so a dbt → Ossie → Cube route exists on paper. Two caveats: the command ships in `cubejs-cli` (1.8.35 on npm), which this project doesn't install (it runs `@cubejs-backend/server` 1.8.8); and I didn't test whether dbt-oss 2.0.8 emits Ossie.

## Not tested (time-box)

- Time-based queries: the time spine model would have to be built in the lake first. I only parsed it.
- Rates with constants (true shooting needs `0.44`), multi-hop joins (player → team-season names), and the default-scope trick Cube's view `default_filters` give: MetricFlow has no equivalent, so every query would have to filter `game_type` itself.
- nao's chat calling `execute_semantic_query` end to end (blocked by finding 5).

## Verdict

Option C is **viable but not ready**. The modelling half works: dbt-oss 2.0.8's new semantic YAML gives a manifest that MetricFlow 0.213 reads, and the SQL it writes gives the golden answers on the lake. What's missing:

- nao's dialect map has no `ducklake` entry (small upstream fix);
- MetricFlow has no default scope like Cube's view `default_filters`;
- MetricFlow has no REST or MCP server of its own, so Cube MCP's role would fall to nao alone.

Keep Cube (ADR 0002). If Cube is ever dropped, the migration is to move the rate formulas from `cube/model/macros/nba_rates.jinja` into dbt `metrics:` and to configure nao's `semantic_layer`. That keeps one formula definition per layer. Don't run both: a MetricFlow layer beside Cube would be a third copy of every rate formula, which `cube:formulas:check` is there to stop.

## Sources

- [Cube changelog: Apache Ossie integration](https://cube.dev/changelog/2026-10-16-changelog-apache-ossie-integration), [Cube blog: introducing Apache Ossie integration](https://cube.dev/blog/introducing-apache-ossie-integration)
- [Cube docs: cube_dbt](https://docs.cube.dev/reference/data-modeling/cube_dbt), [Cube docs: dbt integration](https://cube.dev/docs/guides/dbt)
- [dbt docs: Ossie semantic models](https://docs.getdbt.com/docs/build/ossie-semantic-models)
- Scratch files for this spike (not in the repo): the venv, the scratch dbt copy with the semantic YAML, `compile.py` and the compiled SQL, under the session scratchpad's `mf/`.
