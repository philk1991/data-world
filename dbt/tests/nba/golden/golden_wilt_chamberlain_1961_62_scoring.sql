-- Golden question wilt_chamberlain_1961_62_scoring: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT points_per_game
    FROM
        {{ ref('nba_player_season_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Wilt Chamberlain' AND has_competitive_games)
        AND season_start_year = 1961
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
