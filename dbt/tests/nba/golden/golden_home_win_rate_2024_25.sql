-- Golden question home_win_rate_2024_25: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        COUNT(*) AS games,
        AVG(home_team_won::INTEGER) AS home_win_rate
    FROM
        {{ ref('nba_game_results') }}
    WHERE
        season_start_year = 2024
        AND game_type = 'Regular Season'
        AND NOT is_neutral_site
)

{{ nba_golden_check() }}
