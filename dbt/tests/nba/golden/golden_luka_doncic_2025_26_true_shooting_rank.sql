-- Golden question luka_doncic_2025_26_true_shooting_rank: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        true_shooting_pct,
        rank
    FROM (
        SELECT
            person_id,
            true_shooting_pct,
            ROW_NUMBER() OVER (ORDER BY true_shooting_pct DESC) AS rank
        FROM
            {{ ref('nba_player_season_advanced') }}
        WHERE
            season_start_year = 2025
            AND game_type = 'Regular Season'
            AND is_fg_qualified
    )
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Luka Doncic' AND has_competitive_games)
)

{{ nba_golden_check() }}
