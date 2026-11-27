-- During a season (from its first game to the end of June, after the Finals),
-- the latest game in the marts should be at most a week old: the All-Star break
-- is the longest regular gap. An older one means the upstream Kaggle snapshot
-- has stalled even though the daily load ran (source freshness only sees the
-- load time). Warns rather than fails, because the gap is upstream.
{{ config(severity='warn') }}

WITH seasons AS (
    SELECT *
    FROM
        {{ ref('nba_seasons_dim') }}
),

game_results AS (
    SELECT *
    FROM
        {{ ref('nba_game_results') }}
),

latest AS (
    SELECT MAX(game_date) AS latest_game_date
    FROM
        game_results
)

SELECT
    s.season_label,
    l.latest_game_date,
    CURRENT_DATE - l.latest_game_date AS days_since_latest_game
FROM
    seasons s
CROSS JOIN
    latest l
WHERE
    s.is_current
    AND CURRENT_DATE BETWEEN s.season_first_game_date
    AND MAKE_DATE(s.season_start_year + 1, 6, 30)
    AND l.latest_game_date < CURRENT_DATE - 7
