-- Golden question best_true_shooting_season: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        a.first_name || ' ' || a.last_name AS player,
        a.season_label AS season,
        a.true_shooting_pct
    FROM
        {{ ref('nba_player_season_advanced') }} a
    INNER JOIN
        {{ ref('nba_seasons_dim') }} s
        ON a.season_start_year = s.season_start_year
    WHERE
        a.game_type = 'Regular Season'
        AND a.is_fg_qualified
        AND NOT s.is_current
        AND a.season_start_year BETWEEN {{ nba_first_complete_season() }} AND 2025
    ORDER BY
        a.true_shooting_pct DESC
    LIMIT 1
)

{{ nba_golden_check() }}
