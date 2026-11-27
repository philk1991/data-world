-- Golden question bob_pettit_1958_59_true_shooting: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT true_shooting_pct
    FROM
        {{ ref('nba_player_season_advanced') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Bob Pettit' AND has_competitive_games)
        AND season_start_year = 1958
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
