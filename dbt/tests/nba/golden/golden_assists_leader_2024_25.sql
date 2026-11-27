-- Golden question assists_leader_2024_25: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        first_name || ' ' || last_name AS player,
        assists_per_game
    FROM
        {{ ref('nba_player_season_stats') }}
    WHERE
        season_start_year = 2024
        AND game_type = 'Regular Season'
        AND is_qualified
    ORDER BY
        assists_per_game DESC
    LIMIT 1
)

{{ nba_golden_check() }}
