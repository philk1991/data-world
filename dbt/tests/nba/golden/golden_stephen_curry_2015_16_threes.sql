-- Golden question stephen_curry_2015_16_threes: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT total_three_pointers_made AS three_pointers_made
    FROM
        {{ ref('nba_player_season_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Stephen Curry' AND has_competitive_games)
        AND season_start_year = 2015
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
