-- Golden question league_offensive_rating: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        MAX(lg_offensive_rating) FILTER (WHERE season_start_year = 1985) AS offensive_rating_1985_86,
        MAX(lg_offensive_rating) FILTER (WHERE season_start_year = 2016) AS offensive_rating_2016_17
    FROM
        {{ ref('nba_league_season_baselines') }}
    WHERE
        game_type = 'Regular Season'
)

{{ nba_golden_check() }}
