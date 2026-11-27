-- Golden question bill_russell_1964_65_true_shooting: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT true_shooting_pct
    FROM
        {{ ref('nba_player_season_advanced') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Bill Russell' AND has_competitive_games)
        AND season_start_year = 1964
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
