-- Golden question lebron_james_2012_13_usage: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        usage_pct,
        assist_pct,
        points_per_100
    FROM
        {{ ref('nba_player_season_advanced') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'LeBron James' AND has_competitive_games)
        AND season_start_year = 2012
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
