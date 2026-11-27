-- Golden question most_points_in_a_game: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        first_name || ' ' || last_name AS player,
        points
    FROM
        {{ ref('nba_player_game_stats') }}
    WHERE
        game_type = 'Regular Season'
        AND season_start_year >= {{ nba_first_complete_season() }}
    ORDER BY
        points DESC
    LIMIT 1
)

{{ nba_golden_check() }}
