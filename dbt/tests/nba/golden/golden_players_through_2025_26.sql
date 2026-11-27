-- Golden question players_through_2025_26: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT COUNT(*) AS players
    FROM
        {{ ref('nba_players_dim') }}
    WHERE
        has_competitive_games
        AND first_season_start_year <= 2025
)

{{ nba_golden_check() }}
