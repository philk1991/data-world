-- Golden question luka_doncic_2025_26_scoring: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        games_played AS games,
        points_per_game
    FROM
        {{ ref('nba_player_season_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Luka Doncic' AND has_competitive_games)
        AND season_start_year = 2025
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
