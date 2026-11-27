-- Golden question lebron_points_through_2025_26: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        SUM(total_points) FILTER (WHERE game_type = 'Regular Season') AS regular_season_points,
        SUM(total_points) FILTER (WHERE game_type = 'Playoffs') AS playoff_points
    FROM
        {{ ref('nba_player_season_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'LeBron James' AND has_competitive_games)
        AND season_start_year <= 2025
)

{{ nba_golden_check() }}
