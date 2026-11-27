-- Golden question oscar_robertson_triple_doubles: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT COUNT(*) FILTER (WHERE is_triple_double) AS triple_doubles
    FROM
        {{ ref('nba_player_game_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Oscar Robertson' AND has_competitive_games)
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
