# NBA analytics: a staff-level analytics engineering project

Status (27 Nov 2026): Phases 0–3 on `main`; Phase 4 committed apart from the nao runs (local model 2–3 of 5; the Gemini runs were blocked by its free-tier quota); Phases 5–7 done, uncommitted, apart from Phase 6's optional option D. Decisions: `plans/adr/0001`–`0005`.

## Goal

Someone asking an NBA question gets the same number from the dbt marts, from Cube and from nao, and can trust that number. Today they don't: the review below found the same question answered three different ways, and one Cube measure that is badly wrong.

The project has two parts. First, fix what the review found. Second, settle the boundary between dbt and Cube so the drift can't come back. The second part is the staff-level work: making an architecture decision, writing it down, migrating without breaking consumers, and proving the result with tests that span every tool.

**Done when:**

- A golden-question suite (Phase 5) passes for the same answer from the mart, from Cube and from nao. It runs in CI and in the daily Dagster job.
- No rate or ratio formula is written in more than one place across dbt, Cube and nao.
- Every finding in Part 1 is fixed or has a recorded decision.

---

## Part 1: Review findings (6 Nov 2026)

These are read-only queries against the lake and the running Cube server. All 270 NBA data tests passed (267 pass, 3 warn), but none of them caught the problems below.

### The same question, different answers

| Question | dbt / nao | Cube | Expected |
|---|---|---|---|
| LeBron career points | 52,142 (`nba_player_career_stats`, includes playoffs) | 53,916 (no filter: adds preseason and All-Star) | 43,522 in the regular season, the usual meaning of "career points" |
| Oscar Robertson triple-doubles | 0 (`nba_player_advanced_career`) or 187 (`nba_player_game_stats`) | not available | 187 competitive, 179 regular season |
| Jason Kidd triple-doubles | 105 or 118 | not available | 118; the career mart misses games with no advanced box score |
| Top qualified true shooting season | sensible | Art Spector 1946-47: 6,136% | Cube is wrong |
| Bob Pettit 1958-59 TS% | .523 | .855 | Cube is wrong |
| Bill Russell 1964-65 TS% | .471 | .551 | Cube is wrong |
| Points by team, 2021-22 | team available in `nba_player_season_advanced` | 584 players / 258,712 points under a null team | Cube is wrong |
| Luka Doncic PPG 2025-26 | 33.0 (regular season) | 32.4 (no filter) | 33.5 (64 games, ESPN). 33.0 was itself wrong: a DNP counted as a game, fixed 18 Nov |
| How many players? | 4,958 with a competitive game | 6,969 (`nba_players_dim.count`, includes players with no games and duplicate ids) | 4,958 |

### Findings to fix

1. **Cube's true shooting is wrong before about 1980.** The measure keeps a whole player-season's points but only the attempts from games that recorded them. The median qualified season is out by 148 points in the 1940s, 58 in the 1950s and 5.7 in the 1960s, and 492 qualified seasons show over 100%. The cause is that Cube re-implements `nba_ts` by hand, and the inputs it can see are season totals. From 1990 on it matches dbt exactly. `effective_field_goal_pct` has the same weakness, off by up to 0.013.
2. **`primary_team_id` and `player_team_id` are null for 2021-22.** `nba_player_season_stats` and `nba_player_game_stats` read the raw team id instead of `int_nba_player_games`, which recovers it. That leaves 26,018 game rows with no team. The two season marts also break ties differently (`MODE` vs `ARG_MAX`), so they disagree on 54 further seasons.
3. **No scope is defined.** Cube sums every game type, the career mart sums competitive games, and fans mean the regular season. RULES.md patches this for nao only.
4. **Pre-1955 seasons are silently incomplete.** The source has only the 30 current franchises, so games against defunct teams don't exist. 1946-47 has 18 games across 3 teams, and full schedules only start in 1954-55. As a result, George Mikan shows 8,208 points including playoffs, and early players can qualify on 10 of 12 team games. The decision log's claim that player logs "cover every game from 1946-47" is wrong.
5. **2024-25 has six bad regular-season games.** Four are missing upstream (1,226 of 1,230 games). Two more are 0–0 with no player box but still count as a result, and the raw `winner` is wrong on one of them (22400627: Utah won 128–112 by the team box and play-by-play, but `winner` says Washington). After dropping the 0–0 games, 10 teams show 81 games and SAS 80. *Investigated 10 Nov 2026:* the gap is still in the latest Kaggle version (542) and every cached version since 19 Oct, so re-ingesting doesn't help. All six games are in the play-by-play. Decision: document it as an upstream gap (doc block `nba__upstream_gap_2024_25`, Cube and nao caveats) and report it on Kaggle rather than repair it. Nothing tests for positive scores or complete closed seasons. Separately, four 2026-27 games have no player box, and Mike Farmer's 1962-63 playoff FT% is 1.118.
6. **Double-doubles have two definitions.** The career mart uses the NBA's 1996+ flag; the game mart computes from the box score for every era. League-wide that is 2,184 vs 3,763 triple-doubles.
7. **nao's context contains errors.**
   - RULES.md says `marts.<table>` fails, but `docs/nba/nba_marts.md` tells nao to use it.
   - Both say ratings are 0–1 fractions; `offensive_rating` is about 115.
   - RULES.md says advanced metrics start around 1996; they now cover all eras.
   - The `total_minutes >= 500` qualification rule lives only in prose and isn't scaled to short seasons. In 2024-25, 138 of the 368 players over 500 minutes aren't qualified.

### Smaller findings

- **Duplicated logic:**
  - the competitive game-type list is hard-coded in 6 models;
  - the `season_label` expression in 10;
  - the coverage years (1964, 1973, 1977, 1979) across 9 files;
  - the TS formula is re-typed in `nba_player_clutch_stats`;
  - the league TS CTE is duplicated in two marts;
  - the name fallback is repeated in three.
- **Older marts skip the intermediates.** Seven marts read staging directly. That split caused finding 2 and the name inconsistencies.
- **Tests are thin in places:**
  - no `relationships` tests;
  - no source freshness check;
  - no schedule-completeness test;
  - unit tests cover only 8 of 17 marts and 2 of 5 intermediates. Clutch, shot zones, form and double-doubles have none.
- **Governance gaps:**
  - no CI or pre-commit, so `dbt:docs:check` and `cube:docs:check` only run when someone remembers;
  - no exposures or contracts;
  - `task nao:sync` isn't in Dagster, so nao's context can lag the daily build;
  - `formula_version` is missing from `nba_player_game_stats`, which uses Game Score.
- **Modelling issues:**
  - marts round values, and Cube's `max_*` measures then read the rounded figures;
  - `current_full_name` shows the SuperSonics as the Thunder (no team-by-season dimension);
  - `usage_pct`, `assist_pct` and `rebound_pct` mean the NBA feed's value in the game mart but the box estimate in the season marts;
  - `stg_nba_team_statistics_extended` has no downstream models;
  - NBA naming doesn't follow the project conventions (`stg_nba_games`, not `stg_nba__games`), and `stg_nba_play_by_play` goes well beyond staging;
  - the dbt project is still called `spotify`.
- **Documentation is the strongest area:** all 484 mart columns have comments, and the doc-block and Cube drift checks pass. The weak spots are `nba_marts.md` duplicating dbt by hand and thin staging YAML.

### Checked and clean

- **Rollups:** game → season → career reconciles exactly across 51,536 rows.
- **Team records:** `nba_team_season_summary` and `nba_team_advanced_profile` agree on all 1,717 team-seasons, and head-to-head matches on all 870 pairs.
- **Scores and stints:** scores match across 71,488 games, and stints sum to seasons.
- **League and team maths:** the two league TS calculations agree. All SRS runs converged. Summed-game and season net rating differ by more than rounding on only 6 of 1,086 team-seasons.
- **Keys:** no orphan keys apart from All-Star teams.
- **Historic records:** 73–9, Wilt's 100 and 50.4, and the Kareem, Malone and Jordan totals look right.

---

## Part 2: Target design, splitting work between dbt and Cube

### 2.1 What the industry does

The sources agree on one principle and disagree on one trade-off.

**Where they agree: store additive parts, compute ratios at query time.**

- **Kimball:** ratios are "completely non-additive"; "store the fully additive components" and sum them before computing the ratio, a step "often done in the BI layer or OLAP cube".
- **dbt Labs:** "Prefer computing values in measures and metrics when possible as opposed to in frozen rollups", and "The more we pre-compute and 'freeze' into place, the less flexible our data is." Ratio metrics are defined in the semantic layer from simple metrics, never stored as mart columns.
- **Cube:** dbt projects build "normalized data marts for the semantic layer", and Cube adds "measures, joins, and pre-aggregations" on top.

Finding 1 is exactly the failure this rule prevents. Cube received a frozen season total and had no way to rebuild a correct ratio from it.

**Where they disagree: wide tables or a star schema?**

- **Normalised star** (dbt with MetricFlow, Cube, LookML): the semantic layer does the joins, so pre-joining in dbt is redundant. dbt: "Prefer normalization when possible to allow MetricFlow to denormalize dynamically."
- **Wide tables** (Lightdash): "with today's columnar warehouses, wide and flat often performs better". Keep the star upstream, then "combine the models into wide tables that you surface in the BI layer". This suits self-serve users who can't navigate ten joins.
- **Both camps** keep a star schema upstream. The disagreement is only about what the consuming tool sees.

**Where Cube is heading: views as the published interface.**

- "Cubes should remain private; set `public: false` for all cubes. Only views can be exposed."
- "AI agents query your data model through views," and "Smaller, focused views are easier to navigate and lead to better AI results."
- Agent guidance goes in `meta.ai_context` on views or members (it is ignored at cube level).
- View measures may combine members of different cubes with `multi_stage: true`, which aggregates each part before dividing.

**Why it matters for AI agents.** A semantic layer gets more questions right, but only within what has been modelled.

- dbt's 2026 benchmark: within scope, 98–100% with the semantic layer vs 84–90% for text-to-SQL.
- On the unmodelled schema overall: 72.7% vs 64.5%, with 0% from the semantic layer on questions needing too many joins.
- Its key point: "the Semantic Layer tells you it can't answer. It never returns invalid data. Text-to-SQL will cheerfully give you a wrong number."
- AtScale and Cube report similar gains, but they are vendors.

That explains how nao should work. Defined metrics go through the semantic layer, and SQL over the marts stays as a clearly labelled fallback for exploration.

**Open-source landscape.** dbt Labs moved MetricFlow to Apache 2.0 on 14 Oct 2025 and joined the Open Semantic Interchange (now Apache Ossie). Secondary sources say Cube imports dbt models but not dbt metrics, and whether a working Cube↔Ossie converter exists is disputed. Treat portability between MetricFlow and Cube as unproven.

**What the local spike showed (10 Nov):**

- dbt-oss 2.0.8 rejects MetricFlow's legacy `semantic_models:` YAML with a deprecation warning.
- It accepts the newer format attached to a model (`semantic_model: enabled`, `derived_semantics`, model-level `metrics`). It then writes a `semantic_manifest.json` that includes a ratio metric.
- nao 0.3.31 can run a MetricFlow layer natively (`semantic_layer:` in `nao_config.yaml`, extra `nao-core[semantic-layer]`, DuckDB dialect).
- Not yet tested: whether nao's pinned MetricFlow (>=0.213,<0.214) reads the manifest dbt-oss writes. A time spine model would also be needed.

### 2.2 Options

**A. Thick marts, thin Cube (formalise today's setup).** dbt pre-computes every metric at fixed grains: season, career, team-season. Cube passes columns through and adds simple sums. nao reads the same marts.

- *For:* the least work. SQL users and nao see final numbers. Lightdash's wide-table approach is the closest industry match.
- *Against:* every new grain needs a new mart. A frozen ratio can't be re-aggregated, which is finding 1. Cube still needs its own formulas for any slice the marts don't pre-compute, so drift continues. This is the pattern dbt calls "frozen rollups".
- *Fit:* fine for a dashboard with fixed questions. It doesn't meet the goal here.

**B. Components in dbt, metrics in Cube (recommended).** dbt marts hold atomic-grain facts with additive components (`ts_points`, `ts_fga`, `ts_fta`, `usage_plays`, `usage_opportunity`, …), conformed dimensions, and a small set of non-additive analytic facts at their natural grain (SRS, Oliver ratings). Cube owns joins, every rate (sum over sum), scope and qualification measures, multi-stage calculations (rank, share of total, vs league), and views as the only published interface. nao answers metric questions through the Cube MCP server and uses SQL on the marts only for exploration.

- *For:* one definition per metric, correct at any grain. Matches Kimball, dbt and Cube's own guidance. Cube already serves the dashboards and Claude via MCP. Most of the dbt work is already done, because `int_nba_player_game_context` and `int_nba_player_stints` already compute numerator/opportunity pairs.
- *Against:* nao doesn't support Cube natively, so it would rely on MCP and the model following a "use Cube first" rule. Some metrics can't be split into sums and stay in dbt, so the boundary needs a written rule. Cube multi-stage measures aren't accelerated by pre-aggregations (irrelevant at this data size).
- *Fit:* strong.

**C. MetricFlow in dbt as the single source, Cube kept or retired.** Metrics live in dbt YAML. nao queries them natively, and dbt CI validates them.

- *For:* definitions sit next to the models and ship with every dbt build. Native nao support, open source, and aligned with Ossie.
- *Against:* Cube can't import dbt metrics, so keeping Cube duplicates every definition, which is the problem this project exists to solve. Retiring Cube loses the REST API, the MCP server and the dashboard path, because open-source MetricFlow is a SQL compiler, not a server. dbt-oss's new YAML and MetricFlow 0.213 compatibility is unverified.
- *Fit:* the right answer if Cube is ever dropped. Keep it open as a time-boxed spike (Phase 7).

**D. Option B, with Cube files generated from dbt metadata.** Same runtime split as B, but authors declare components and metrics in dbt `config.meta`, and a script generates the Cube YAML. This extends `cube/scripts/sync_dbt_descriptions.py` from descriptions to measures. It is the Lightdash idea of "metrics in dbt YAML" with Cube as the engine.

- *For:* one place to write things, with the dbt docs, the Cube model and nao's context all generated from it.
- *Against:* it builds a home-grown compiler. Worth it only once the hand-written Cube model has stabilised.
- *Fit:* a good Phase 6 follow-on to B, not a starting point.

| | A: thick marts | B: components + Cube metrics | C: MetricFlow | D: B, generated |
|---|---|---|---|---|
| One definition per metric | no | yes | only if Cube retired | yes |
| Correct when re-aggregated | no | yes | yes | yes |
| Dashboards / Cube MCP keep working | yes | yes | only if Cube kept (duplicates) | yes |
| nao support | SQL only | MCP | native | MCP |
| Effort | low | medium | medium to high | high |
| Industry alignment | Lightdash wide tables | Kimball, Cube, dbt principle | dbt / Ossie direction | Lightdash-style authoring |
| Staff-level learning | low | high | high | high |

**Recommendation: B now, with D as a later step and C as a spike.** B is the only option that keeps every consumer working and leaves exactly one definition per metric. It also makes the fewest changes to what already works.

### 2.3 Where things live

| Concern | Layer | NBA example |
|---|---|---|
| Rename, cast, turn zero-filled stats back into nulls | dbt staging | `null_if_unrecorded`, `nba_minutes` |
| Entity resolution and game-grain enrichment | dbt intermediate | team recovery, opponent pairing, player-sum fallback |
| Per-game opportunity denominators | dbt intermediate → fact | `usage_opportunity`, `assist_opportunity`, `on_court_share` |
| Atomic facts with additive components | dbt marts (facts) | player-game, team-game, shot event |
| Row-level business attributes | dbt marts | `is_competitive`, `is_neutral_site`, `is_double_double`, `coverage_tier` |
| Conformed dimensions | dbt marts (dims) | player, team, team-season (name as of that season), season, game type |
| Non-additive analytic facts (needs iteration, a model or a window) | dbt marts, tagged non-additive | SRS, Oliver ratings, as-of form, league baselines |
| Every ratio, rate and per-game average | Cube measure (sum over sum) | TS%, eFG%, PPG, win%, usage%, net rating |
| Default scope | Cube measure `filters` and views | `career_points` = regular season only |
| Qualification at query time | Cube segment, on a dbt flag | `qualified` segment on `is_qualified` |
| Rank, share of total, vs league, period over period | Cube multi-stage measures | `field_goal_pct_vs_league` |
| Display rounding and formats | Cube `format`, consumer | never `ROUND` in a mart |
| Published interface for BI, MCP and agents | Cube views (cubes private) | `player_season`, `team_season`, `game` |
| Agent instructions | Cube `ai_context`, plus RULES.md generated from it | grain, scope, coverage caveats |
| Ad-hoc exploration | nao SQL on marts, labelled as unofficial | "which arenas had the most overtime games" |

**Rule for the boundary:** if a value can be rebuilt from additive columns by a sum over sum, dbt stores the parts and Cube owns the ratio. If it can't, dbt computes it at its natural grain, tags it `meta.additive: false`, and Cube exposes it as a dimension or a non-aggregating measure that is never summed or averaged across rows.

### 2.4 Worked examples

- **True shooting.** `nba_player_game_stats` gains `ts_points`, `ts_fga` and `ts_fta`, set only where both attempt counts were recorded. Cube: `true_shooting_pct = SUM(ts_points) / (2 * (SUM(ts_fga) + 0.44 * SUM(ts_fta)))`. This is the same at game, season, career or any filter, and fixes finding 1 by construction. The 0.44 lives in Cube only; dbt's `nba_ts` macro remains for the non-additive marts.
- **Career points.** Cube measures `points` (no filter), `regular_season_points` and `competitive_points`, using measure `filters` on `is_competitive` / `game_type`. The `player_career` view publishes the agreed default from Phase 0.
- **Usage, assist, rebound, steal and block %.** These are already numerator/opportunity pairs per game in `int_nba_player_game_context`. Expose them on the player-game fact and divide in Cube. `nba_player_stint_advanced` and `nba_player_season_advanced` then become checks against Cube rather than sources.
- **Oliver individual ratings.** Not additive: they are computed from stint totals. They stay in dbt at stint grain (`additive: false`). The season value remains points produced over individual possessions, both of which are additive, so Cube can still own the season ratio.
- **SRS.** It is solved by iteration, so it stays in dbt at team-season grain and is exposed as a team-season dimension.
- **Qualification.** `is_qualified` (70% of team games) is a row attribute and stays in dbt. The 500-minute rule for advanced stats becomes a second, scaled dbt flag, and Cube exposes both as segments. RULES.md stops defining thresholds.
- **Double-doubles.** One box-score definition on the game fact; Cube counts it. The career mart's NBA-flag version is retired.
- **Team names.** A new team-season dimension carries the name as of that season. `nba_team_dim` keeps the current identity.

### 2.5 Shape of the marts

The atomic facts already exist (`nba_player_game_stats`, `nba_team_game_stats`), so the reshaping is smaller than it sounds:

- add components and flags to the two game facts, plus a shot-event fact for zones and clutch;
- add the dimensions: `nba_seasons_dim`, `nba_game_types_dim`, `nba_team_seasons_dim`;
- keep the non-additive marts (team advanced profile, SRS, form, baselines, stint advanced), tagged;
- move `nba_player_season_stats`, `nba_player_career_stats`, `nba_player_season_advanced`, `nba_player_advanced_career` and `nba_team_season_summary` in Cube onto the facts, as dbt advises: "build in parallel so you can audit … and deprecate old marts gracefully."

Whether the rollup marts stay as convenience tables for SQL users (reconciled to Cube by test) or are retired is decision 0.4.

---

## Part 3: Plan

### Phase 0: decisions, written up as short ADRs in `plans/adr/` (done 10 Nov)

- [x] 0.1 Career = regular season by default, playoffs as the alternative, one row each so they add up; play-in and Cup final count toward neither (ADR 0001).
- [x] 0.2 Option B: components in dbt, metrics in Cube (ADR 0002).
- [x] 0.3 Seasons before 1954-55 excluded from careers, Cube and nao's defaults; kept and tagged in game and season marts (ADR 0003).
- [x] 0.4 Rollup marts kept as convenience tables, reconciled by construction; `nba_<entity>` names kept (ADR 0004).
- [x] 0.5 nao: Cube for defined metrics, SQL for exploration, SQL answers say so (ADR 0005).

### Phase 1: correctness fixes from the review (done 10 Nov)

- [x] `int_nba_player_games` now covers every game type (`is_competitive` flag), nulls impossible shooting pairs and owns the double-double definition. `nba_player_season_stats` and `nba_player_game_stats` are built on it: teams recovered (2021-22 has no null teams), one primary-team rule (most games, then minutes, then lower id), shared with `nba_player_season_advanced`.
- [x] Career marts rebuilt per ADR 0001 and 0003; career double-doubles counted from the box score (Oscar Robertson 179, Kidd 107, matching the game mart).
- [x] Cube TS/eFG fixed properly rather than as a stopgap: the season mart exposes `ts_*` / `efg_three_pointers_made`, and Cube divides their sums (Pettit 1958-59 .523, matching dbt).
- [x] Data tests: `assert_nba_played_games_have_scores`, `assert_nba_closed_seasons_complete` (known exceptions 1955, 1956, 2012, 2019, 2024 with reasons), `assert_nba_player_shooting_is_possible`, `assert_nba_career_reconciles_with_seasons`. 0–0 no-result games dropped in staging; 2024-25's four missing games recorded as an upstream gap.
- [x] nao: RULES.md corrected (units, coverage, default scope, `is_qualified` replaces the 500-minute rule); `nao/docs/nba/nba_marts.md` generated from dbt by `task nao:sync`.
- [x] Decision log corrected on pre-1955 coverage; field guide updated for the career grain.

Acceptance met: every row of the Part 1 answer table now gives the expected value from the marts and from Cube (LeBron regular-season career 43,522 in both; Doncic 2025-26 33.0, corrected to 33.5 on 18 Nov; 4,958 players, 4,956 after the same fix; 2021-22 points grouped by real teams).

### Phase 2: conformed dimensions and flags (done 10 Nov, except where noted)

- [x] `nba_seasons_dim`: label, `is_current`, `coverage_tier`, `is_in_coverage`, games and teams per season.
- [x] `nba_game_types_dim` with `is_competitive`, `is_career`, `counts_toward_standings`; `is_competitive` on the player game and season marts.
- [x] `nba_team_seasons_dim` with the name, city and abbreviation as of that season (abbreviations trimmed in staging).
- [x] `dbt/macros/nba_scope.sql`: season label (was copied in 10 models), competitive and career game types (6), coverage years (9 files), the coverage cutoff var.
- [x] `relationships` tests on the player season, career and team-season marts. Team-game facts → `nba_team_seasons_dim`: *done 27 Nov* as singular test `assert_nba_team_games_have_team_seasons` on (`team_id`, `season_start_year`), both sides of `nba_team_game_stats` and the competitive games of `nba_game_results` (All-Star teams and visiting international clubs in preseason have no team-season).

### Phase 3: components in dbt, metrics in Cube

Already started: Cube filters to seasons from 1954-55 through `nba_seasons_dim`, has `regular_season` / `playoffs` / `career` / `completed_seasons` / `competitive` / `has_competitive_games` segments, and computes TS% and eFG% from components.

Found while doing Phases 1–2, to settle here:

- [x] **Shooting leaderboards need an attempts minimum.** With `qualified` + `completed_seasons`, the top true shooting seasons were low-volume centres who qualify on games but take few shots. *Done 10 Nov:* the user chose the NBA's makes minimums (300 FG, 82 3P, 125 FT since 2013-14), scaled to the team's games like `is_qualified`. dbt flags `is_fg_qualified` (gates FG%, eFG%, TS%; also on season advanced), `is_3p_qualified` and `is_ft_qualified` come from the `nba_shooting_qualified` macro in `nba_scope.sql`. Cube segments are `fg_qualified`, `three_point_qualified` and `free_throw_qualified`, and nao's rules use the flags in place of `is_qualified` for shooting. Top completed-season TS is now Gobert 2021-22 (.732) in both the mart and Cube. Known trade-off: the modern minimums are strict for low-volume eras (1985-86 has one 3P-qualified player; 1960-61 has 23 FG-qualified). Basketball-Reference's era table would fix that if it matters later.
- [x] Career needs no segment. *Done 10 Nov, differently:* view `default_filters` (Cube 1.8.8, Tesseract planner) make the player views Regular Season until a query filters `game_type`, which is the default scope with no extra measures. Measure-level `filters` (`regular_season_points`, `playoff_points`) were dropped: the view's default filter would cut the playoff ones to nothing. Probed 10 Nov: grouping by `game_type` or applying a segment does not lift a default filter; only a filter on the member does.

- [x] Add additive components to the player-game and team-game facts. *Done 10 Nov:* `nba_player_game_stats` gains `ts_*`, `efg_three_pointers_made`, the seven `*_opportunity` pairs, `tov_pct_*`, `player_possessions` and `per_100_*` from two macros (`nba_shooting_components`, `nba_player_rate_components`), which the season mart and stints now also call, so the rule lives once. Components are null before their coverage season, so no consumer repeats the years. Checked: summed game components equal the stints and season mart exactly; stint, season and career marts unchanged apart from floating-point noise. Team games: `possessions` unrounded; season and league possessions are now sums of the per-game estimates (decision log, reversed: Cube and dbt disagreed by up to 0.5 ORtg a season otherwise).
- [x] Shot-event fact for zones and clutch (from the play-by-play), split out of the item above. *Done 12 Nov:* `int_nba_play_events` holds every player event with the one clutch definition (score before the event, team margin, opponent); `nba_shot_events` is one row per field goal and free throw (8.4M rows, 1996-97 on) with zone, distance, `is_clutch` and `is_go_ahead`. `nba_player_shot_zones` and the clutch shooting in `nba_player_clutch_stats` are now rollups of it, with identical values to before on all 134,469 zone rows and 22,245 clutch rows. Cube: private `nba_shot_events` cube and a public `shot` view (Regular Season by default, `clutch` segment), reconciled with both marts (99,735 zone rows and 14,651 clutch rows). Unit tests cover the clutch window and the zone and go-ahead rules. Curry 2015-16 through the view: TS .669, clutch TS .637.
- [x] Remove `ROUND` from marts; set display formats in Cube. *Done 11 Nov:* about 140 display `ROUND`s unwrapped across 14 marts and `nba_player_metric_columns` (kept: parsing logic such as overtime periods and mm.ss minutes, the cm/kg conversions, the SRS solver). Why it mattered: rounded columns flipped by 0.1 between builds with identical data (floating-point summation order at a .x5 boundary). Cube measures carry d3 formats (`.3f` rates, `.1f` per-game/ratings/pace, `,.0f` counts); the MCP server's `describe_model` passes them on and its instructions say to display at that precision; nao's rules say to round in the answer. Unit tests still pass, since dbt compares at the precision written in the expectation.
  - [x] Follow-up: `nba_player_clutch_stats` writes the true shooting formula by hand instead of calling `nba_ts`. *Done 12 Nov.*
- [x] Cube: set cubes to `public: false`. Build `player_game`, `player_season`, `player_career`, `team_game`, `team_season` and `league_season` views. Add rates as sum over sum, scope measures, segments and multi-stage vs-league measures. Add `ai_context` per view.
  - [x] *10 Nov:* NBA cubes private; views `player_season`, `player_career`, `team_season`, `game` and `player` in `cube/model/views/nba.yml`; new `nba_team_seasons_dim` cube gives names as of the season; MCP instructions, smoke test, `/cube-develop` and CLAUDE.md point at the views. Checked: LeBron 43,522 RS / 52,043 both; 2007-08 SuperSonics; 2024-25 has 1,315 competitive games. Cube 1.8.8 has no `ai_context`, so view descriptions carry the agent guidance. Private cubes are hidden from `/meta` but the API still answers direct queries to them.
  - [x] *10 Nov:* `player_game`, `team_game` and `league_season` views on new cubes over `nba_player_game_stats`, `nba_team_game_stats` and `nba_league_season_baselines`, plus an `nba_opponent_seasons_dim` cube (extends the team-season one) for opponent names. `team_game` has vs-league measures weighted by the selection's own possessions or attempts, which work over any seasons; Cube's `multi_stage` wasn't needed. Checked against the marts: Warriors 2016-17 ORtg 115.6 / DRtg 104.0 / pace 99.7; league ORtg 1985-86 107.6 and 2016-17 108.8; LeBron 2012-13 usage .299, AST% .357, 37.1 pts/100.
  - [x] Follow-ups: rebase `player_season` / `player_career` rates onto the game cube so each Cube rate formula exists once (today the TS/eFG formulas appear in both player cubes); `nba_player_season_advanced` and `nba_player_stint_advanced` compute their own league TS instead of reading `nba_league_season_baselines`; the career mart's coverage `FILTER`s are now redundant. *Done 12 Nov, the first differently:* rather than joining the season views to the game cube (two fact cubes in one view), every Cube rate formula is now a Jinja macro in `cube/model/macros/nba_rates.jinja` (true shooting, eFG, TOV%, per 100, pace, TS attempts) that each cube imports; Cube 1.8.8 renders YAML models with Jinja syntax, and the import sits in a YAML comment so the raw files still parse. The advanced marts read `lg_true_shooting_pct` from the baselines (values identical); `nba_player_advanced_career` lost its redundant coverage `FILTER`s. Reconciliation unchanged.
- [x] Tag non-additive marts `meta.additive: false` and expose them as dimensions. *Done 12 Nov:* all 15 NBA fact marts declare `config.meta.additive`; the 7 that are `false` list their `non_additive_columns` (team advanced profile, team form, league baselines, shot zones, clutch, and the three advanced player marts, whose rates have their components on the game fact). `task cube:additivity:check` (`cube/scripts/check_additivity.py`) enforces the tags and fails on a Cube measure that sums or averages a listed column; weighted sums such as the vs-league ratings pass. `team_season` gains SRS, strength of schedule, Pythagorean and luck wins as dimensions from a private `nba_team_advanced_profile` cube (one-to-one join, Regular Season rows). nao's generated `nba_marts.md` states each table's additivity and RULES.md says not to re-aggregate.
- [x] Reconciliation tests: each retired or kept rollup mart equals the Cube result within rounding. *Done 12 Nov:* `task cube:reconcile` (`cube/scripts/reconcile_marts.py`, needs `task cube:dev`) compares every row of six pairs: player careers, player seasons and advanced seasons (from `player_game`), team advanced profile and team season summary (from `team_game`), league baselines. About 85,500 rows, tolerance 1e-9 because the marts are unrounded; it now passes. The first run found four real disagreements, all fixed: per-game averages in the season and career marts divided recorded totals by every game (now by new `games_with_*` columns; decision log); the advanced marts' eFG% used raw threes made rather than `efg_three_pointers_made`; Cube's team 3PA rate was 0 before 1979-80 where dbt is null (new `three_par_field_goals_attempted`); `lg_possessions` is null for seasons with incomplete boxes by design, so it is left out of the comparison.
  - [x] Follow-up: `nba_player_advanced_career.minutes_per_game` counted minute-recorded games at the stint level. *Done 12 Nov:* it divides by games with minutes recorded, and now equals the career mart's minutes per game on all 7,478 rows (1,026 changed).
  - [x] `nba_team_head_to_head` exposed averages without totals. *Done 27 Nov:* `total_points_for` and `total_points_against` (doc blocks shared with `nba_team_season_summary`); every competitive game has both scores, so each average is its total over `games_played`, checked on all 870 pairs. CI: Phase 6.

Acceptance: no rate formula appears in more than one of dbt, Cube and nao (a grep in CI). *Met 12 Nov, as one definition per layer:* the rollup marts are kept (ADR 0004), so dbt keeps its formulas in `dbt/macros/nba_metrics.sql` and Cube has its own in `cube/model/macros/nba_rates.jinja`; nao has none. `task cube:formulas:check` (`cube/scripts/check_formulas.py`) fails on a formula constant (0.44, `0.5 *`, `48 *`) anywhere else in dbt SQL, Cube `sql` values or nao's rules and docs, and `task cube:reconcile` proves the two definitions agree. Fixing it moved two stray copies into new dbt macros (`nba_plays` for usage and TOV%, `nba_ts_attempts` for TS points added). Wiring the check into CI is Phase 6.

### Phase 4: route nao through Cube

- [x] Register the Cube MCP server. *Done 13 Nov, differently:* nao 0.3.31's chat server reads `nao/agent/mcps/mcp.json`, not the `mcp:` key of `nao_config.yaml`. It starts `cube/mcp/server.py` over stdio and writes one OpenAPI spec per tool under `nao/agent/mcps/cube/`. The agent calls them through its `mcp_call` tool. The paths start `${NAO_DEFAULT_PROJECT_PATH}`, because the server runs from inside the `nao_core` package. Checked: discovery finds `describe_model`, `query` and `generated_sql`.
- [x] Generate the Cube part of RULES.md from Cube's `/meta`. *Done 13 Nov:* `task nao:sync` writes `## Cube views (generated)`, which holds every view's description (the agent guidance) and member names, plus the current and last completed season. The model can then write a query without calling `describe_model` on the whole model, which is 90K characters, too long for the local model's 32K context. Without Cube running, the previous section is kept. The hand-written top of RULES.md now routes every number through Cube, with the call shape spelled out, and labels SQL as exploration. The table section was already generated from dbt (Phase 1).
- [ ] Ask the questions through nao. Five Luka Doncic 2025-26 shooting questions are in `nao/tests/luka_doncic/` (`task nao:test`): splits, TS% rank, shot zones, clutch, threes rank. Each records its expected answer, checked to agree between Cube and the marts. Each test asserts a `mcp_call` to Cube, because nao's own data verification only reads SQL results. Running them needs `NAO_API_KEY` in `nao/.env`, which isn't set yet. Then re-run the Curry shot-zone and clutch questions from `plans/nao-hosted-model-plan.md`. RULES.md grew from 26K to 42K characters, so nao's prompt is about 15K tokens of the local model's 32K. If `nao-qwen3:14b` doesn't call Cube reliably, the hosted-model plan is next.
  - *First manual test, 13 Nov:* single-player answers came through Cube correctly: TS .616, and threes 254/694 (.366). It failed in three ways:
    - It invented a `true_shooting_pct_rank` member, a `player_shot_zones` cube and a `person_id` (1623423, nobody).
    - Every SQL fallback used `database_id: "duckdb_local"`, nao's uninstalled scratch engine.
    - After an error, it answered with the league-wide figure.
  - Fixes:
    - The Cube MCP server returns rows as arrays led by a row number, about a third of the size, so a leaderboard position is read rather than counted. An unknown-member error now explains how to rank.
    - RULES.md now covers ranking, the `shot` view for zones and clutch, looking players up by name, and `database_id: "lake"`.
  - The model inventing names it was given correctly is the signal for the hosted-model plan.
  - *First `task nao:test` run, 17 Nov* (the key is `NAO_API_KEY` in the root `.env`, which the Taskfile loads): 3 of 5 pass the Cube-call assertion, on a server started before the last RULES.md edit.
    - Splits and threes rank: correct, through Cube. The threes run first invented `sum_total_three_pointers_made`.
    - TS rank: TS .616 through Cube, but it gave no rank and filtered `is_qualified` instead of `fg_qualified`.
    - Shot zones: every number right, but from SQL on `nba_player_shot_zones`, not the `shot` view, and not labelled as SQL.
    - Clutch: 19/44 right, from SQL, but it reported the clutch mart's `true_shooting_pct` (his whole-season .616) as clutch TS (.620). The column name invites that.
  - **Games played counted DNPs** (found checking the answers against ESPN, 17 Nov): Luka showed 65 games and 33.0 PPG; ESPN and Land of Basketball give 64 and 33.5. The raw feed lists a player who didn't play as a 0-minute, all-zero line with no DNP comment, and `int_nba_player_games` counted any row with minutes. Zero minutes alone can't decide it: since 2019-20 about 570 rows are zero-second substitutions (around free throws) and about 460 are stints under a minute rounded down to 0, and public sources count them. *Fixed 18 Nov:* a game counts if minutes are over 0, any box stat or plus-minus is non-zero, or (1996-97 on) the player has a play-by-play event. That drops 5,084 rows (1,794 before 1964, 1,086 from 1964 to 1995, 2,204 since), 83 qualified seasons, 9 career rows and 7 competitive players. `nba_players_dim` now reads the intermediate instead of repeating the filter. `assert_nba_games_played_match_public_counts` pins seven 2025-26 counts to ESPN (four DNPs, three zero-second appearances). `cube:reconcile` passes for the six rollup pairs; the two shot comparisons timed out inside Cube (10 min), and the shot fact is untouched by the change.
  - *Rerun on the restarted server, 18 Nov* (current RULES.md): 2 of 5 pass, and none is fully right by the project's own rules. Every number it gave was correct for the query it ran; the failures are routing and judgement. Clutch: an empty answer with no tool call. Splits: right, but from SQL (it went through Cube on 17 Nov). Zones: right, from SQL again, unlabelled. Threes: 254 through Cube, then asked whether to rank instead of ranking. TS rank: "58th" among `is_qualified` players, not 31st among `fg_qualified`. Each question took 3–6 minutes of agent time. Two runs on the same rules give different routes, so the local 14B model is the limit: next is `plans/nao-hosted-model-plan.md`.
  - *Hosted model, 27 Nov:* nao's default is now Gemini 3.8 Flash on the free tier (`plans/nao-hosted-model-plan.md` steps 2–3 and 7; `nao debug` needed the `gemini` extra, now in `requirements.txt`). The Luka expectations were rechecked against the rebuilt lake (TS still 31st of 125). Two runs, 21:08 and 21:46, both 0 of 5 and **no answers at all**: the first got 503 "high demand" and two timeouts, the second "exceeded your current quota" on four questions and 503 on one. So routing on Gemini is still untested. nao re-sends a ~15K-token prompt at every agent step, which eats a free tier's tokens per minute quickly. Next: rerun when the quota resets (`task nao:test -- -s luka_doncic`, then `-s golden`); if the free tier can't hold a run, the plan's step 6 (OpenRouter, then Groq) or a paid Flash key at a fraction of a cent per question.
  - Separately, `nba_players_dim` holds 262 extra ids for international club players in NBA preseason exhibitions (Luka Doncic: 1962937071 and 1962937441, Real Madrid 2015-16 and 2016-17, besides 1629029). *Done 13 Nov:* the dim has a `has_competitive_games` column, defined once in dbt. Cube exposes it as a dimension and as the `competitive_players` segment, renamed from `has_competitive_games` to avoid clashing with the dimension's name. nao's rules use both.
    - Names aren't unique even among players with games: 42 names belong to two or more players, such as the three Charles Smiths, two of them in overlapping seasons.
    - The `player` view description and RULES.md say to tell same-named players apart by seasons, then team, and to say which one was used.

### Phase 5: golden questions (done 27 Nov, except nao's run)

- [x] 15–25 questions with expected answers. *Done 27 Nov:* 22 in `dbt/tests/nba/golden/nba_golden_questions.yml`: the Part 1 table (Kareem's career, LeBron through 2025-26, the Robertson and Kidd triple-doubles, the Pettit and Russell TS%, the best TS season, 2021-22 team points, Luka's scoring and TS rank, the player count), 2015-16 Warriors, 1995-96 Bulls, Wilt's 100 and 50.4, league ORtg 1985-86 and 2016-17, LeBron 2012-13 usage, the 2024-25 scoring and assists leaders, 2024-25 home win rate without neutral sites, Curry's 402 threes and 2015-16 clutch. Answers are pinned to completed seasons: LeBron's regular-season total moved from 43,522 on 6 Nov to 43,606 with 2026-27 games, so the question asks "up to 2025-26" (43,440), and the player count likewise (4,900). Each was checked against public figures where they exist; Robertson's 179 is two short of Basketball-Reference's 181 (upstream box scores), noted in the file.
- [x] A check per question on the marts, on Cube and in nao. *Done 27 Nov, differently:* the YAML is the one copy of each question and answer, so the three layers can't drift apart. dbt reads a singular test's `meta` (probed: dbt-oss renders `model.config.meta` in a test), so each `golden_<name>.sql` answers from the marts and macro `nba_golden_check` compares with `meta.expected` (numbers within `meta.tolerance`, written at display precision; strings exactly). Cube: a script rather than a pytest, like the other Cube checks (`task cube:golden`, `cube/scripts/check_golden.py`, reading `meta.cube`: a query and where each answer is read, including a row number for ranks); the REST client the scripts shared by copy is now `cube/scripts/cube_api.py`. nao: `task nao:golden:write` writes `nao/tests/golden/` (asserting a Cube call, expected answer in a comment). Checked: 22/22 on the marts and 22/22 through Cube; a wrong number, a wrong name and a wrong rank each fail on both sides.
- [x] Run in CI and after `nba_pipeline` in Dagster. *Done 27 Nov:* the dbt half runs in every `dbt build`, so in `nba_pipeline`; Cube's half is the asset check `cube_answers_golden_questions` in the same job (warns when Cube isn't running) and part of `task ci:lake`. GitHub Actions can't reach a lake or Cube, so it runs only the static checks (Phase 6).
- [ ] Run the golden questions through nao: `task nao:golden:write && task nao:test -- -s golden`. Waiting on the Gemini run below.

### Phase 6: governance (done 27 Nov, except option D)

- [x] Investigate a DuckLake commit stall seen on 10 Nov: two small tables (`nba_players_dim`, `nba_team_head_to_head`) took 12 minutes in one `dbt build` while waiting on each other's commits; the same build took about a minute before and after. Seen again later on 10 Nov (a full NBA build past a 15-minute timeout, 1m 4s when rerun) and on most builds by 17 Nov (17–32 min). *Investigated 27 Nov; not reproduced, cause not found:*
  - Two builds with Cube and nao both attached: the 13 contracted marts in 54s, then the full NBA build (433 nodes) in 1m 38s while `pg_stat_activity` was sampled every 10s. No sample waited on a lock; the only waits were `Client:ClientRead`.
  - The retry settings can't explain it: 50 retries starting at 50 ms with ×1.1 backoff give up after about 58s in total, so a 12–30 minute stall isn't retries running out. Something held a commit, or the client, for minutes.
  - Not the catalog's size: it holds 17,586 snapshots (back to 30 Oct) and builds were fast anyway. The weekly `lake_maintenance` job hasn't run since then because Dagster's daemon isn't running; `task lake:maintain` is due (it expires snapshots older than 7 days, which can't be undone).
  - Next time a build stalls, run `task lake:activity` (new: every catalog connection's state, wait event, transaction age and blocking pids) before stopping it.
- [x] CI. *Done 27 Nov:* `task ci:static` (dbt parse, `dbt:docs:check`, `cube:docs:check`, `cube:formulas:check`, `cube:additivity:check`, SQLFluff on the models) needs no lake, Postgres or Cube; dbt parse was checked against an unreachable catalog. `.github/workflows/ci.yml` runs it on every push and pull request; its first run on GitHub (27 Nov, commit 77e5129) passed, dbt-oss on Linux included. `task ci:lake` (NBA unit tests, golden questions on the marts and through Cube, `cube:reconcile`) needs the lake and Cube, so it runs locally; it passed in full on 27 Nov, the two shot comparisons included (they had timed out on 18 Nov). SQLFluff found one layout error in `int_nba_player_game_context`, fixed.
- [x] dbt exposures for Cube views, nao and the field guide. *Done 27 Nov:* `models/marts/nba/exposures_nba.yml`: `cube_nba_views` (the 12 marts the cubes read), `nao_nba_agent` (all 21 NBA marts) and `nba_metrics_field_guide` (its 13 tables, intermediates included). dbt-oss's `ls` has no exposure resource type, but `-s +exposure:<name>` selects upstream.
- [x] Contracts on the published facts and dimensions. *Done 27 Nov:* enforced on the five `_dim`s and the eight facts behind Cube's views (`nba_player_game_stats`, `nba_player_season_stats`, `nba_team_game_stats`, `nba_game_results`, `nba_shot_events`, `nba_league_season_baselines`, `nba_team_advanced_profile`, `nba_team_season_summary`): 397 columns typed from the built tables, YAML order matched to the tables first so no column moved. Checked: a wrong type fails the build before anything is written (dbt-duckdb names the column and both types).
- [x] Source freshness for `raw_nba`; a latest-game-date check. *Done 27 Nov:* `raw_nba_games.ingested_at` warns after 2 days and errors after 7 (`task dbt:freshness`); `assert_nba_latest_game_is_recent` warns when, during a season (first game to 30 June), the latest game in the marts is over a week old: the load ran but the upstream snapshot stalled.
- [x] `nao:sync` and `docs:nba-guide` as Dagster steps after the NBA dbt build. *Done 27 Nov:* assets `nao_nba_context` and `nba_metrics_field_guide` (group `nba_downstream`, `assets/nba_downstream.py`) depend on every NBA mart and run in `nba_pipeline`, plus the Cube golden-questions check. Checked by materialising them: nao's context picked up the new head-to-head totals, and Cube passed 22/22 inside Dagster.
- [x] Unit tests for the form and double-double logic, and for the `nba_minutes` and `null_if_unrecorded` macros. *Done 27 Nov:* six tests. Double-doubles and triple-doubles at exactly 10, with unrecorded stats; the games-played rule (a 0-minute foul or plus-minus counts, an all-zero pre-1996 line is a DNP); team form windows from prior games only (no streak logic exists to test), with playoff resets, skipped games without a full box and same-day league totals excluded; minutes parsed as mm.ss or decimals by the team total; and stats nulled only when no player in the game recorded them. Each was shown to fail with a wrong expectation. 27 NBA unit tests pass. One untested edge case: a date where every game lacks a full box has no `league_daily` row, so those teams get a null league-to-date rating.
- [ ] Optional, option D: generate Cube measures from dbt `meta`, extending `sync_dbt_descriptions.py`.

### Phase 7: MetricFlow spike, time-boxed to a day (done 27 Nov)

- [x] Install `nao-core[semantic-layer]` in a throwaway venv and check whether MetricFlow 0.213 reads dbt-oss 2.0.8's new-style `semantic_manifest.json`. Add a time spine model. *It does, with the new semantic YAML on the model entry; the legacy top-level blocks are ignored.*
- [x] Run three golden questions through `execute_semantic_query`. *Kareem 38,387, Luka 64 games and 33.5, Curry 402: all right, compiled by nao's MetricFlow code and run on the lake. nao itself refuses `ducklake` databases for the semantic layer.*
- [x] Write up whether option C would be viable if Cube were ever dropped, and check whether Cube has a working Ossie importer yet. *`plans/metricflow-spike.md`: viable but not ready (nao's ducklake refusal, no equivalent of view default filters, a third copy of formulas if run beside Cube); Cube 1.8.3+ can import Ossie files through `cubejs-cli`, which this project doesn't install. Keep Cube.*

### What to show for staff level

- ADRs for every Phase 0 decision, each with options considered, the choice and its consequences.
- A one-page design doc (Part 2) and a metric dictionary generated from Cube views.
- A before/after table: the Part 1 answer table, then the same questions passing from all three tools.
- The golden-question suite in CI, plus a migration with no consumer outage (parallel build, reconciliation, then deprecation).

## Sources

- Kimball Group, [Additive, semi-additive, and non-additive facts](https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/dimensional-modeling-techniques/additive-semi-additive-non-additive-fact/)
- dbt Labs, [Semantic Layer best practices: conclusion](https://docs.getdbt.com/best-practices/how-we-build-our-metrics/semantic-layer-9-conclusion), [Refactor a rollup](https://docs.getdbt.com/best-practices/how-we-build-our-metrics/semantic-layer-8-refactor-a-rollup), [Building semantic models](https://docs.getdbt.com/best-practices/how-we-build-our-metrics/semantic-layer-3-build-semantic-models), [Advanced metrics](https://docs.getdbt.com/best-practices/how-we-build-our-metrics/semantic-layer-5-advanced-metrics)
- dbt Labs, [Semantic Layer vs. Text-to-SQL: 2026 benchmark](https://docs.getdbt.com/blog/semantic-layer-vs-text-to-sql-2026)
- dbt Labs, [Announcing open source MetricFlow](https://www.getdbt.com/blog/open-source-metricflow-governed-metrics) (14 Oct 2025); [OSI commitment](https://www.getdbt.com/blog/dbt-labs-affirms-commitment-to-open-semantic-interchange-by-open-sourcing-metricflow)
- Cube, [dbt recipe](https://docs.cube.dev/recipes/data-modeling/dbt), [Style guide](https://docs.cube.dev/recipes/data-modeling/style-guide), [Views](https://docs.cube.dev/docs/data-modeling/views), [AI context](https://docs.cube.dev/docs/data-modeling/ai-context), [Designing metrics](https://docs.cube.dev/recipes/data-modeling/designing-metrics), [Multi-stage calculations](https://docs.cube.dev/docs/data-modeling/concepts/multi-stage-calculations)
- Lightdash, [Modeling strategies](https://docs.lightdash.com/semantic-layer/modeling-strategies)
- Secondary, vendor or disputed: [AtScale benchmark](https://www.atscale.com/blog/semantic-layer-text-to-sql-accuracy/), [Atlan: dbt Semantic Layer vs Cube](https://atlan.com/know/ai-agent/semantic-layer/dbt-semantic-layer-vs-cube/), [Datus: converting semantic models to Ossie](https://datus.ai/blog/convert-semantic-models-to-ossie/)
