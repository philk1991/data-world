-- Golden question kareem_career_points: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT total_points AS points
    FROM
        {{ ref('nba_player_career_stats') }}
    WHERE
        person_id = (SELECT person_id FROM {{ ref('nba_players_dim') }} WHERE player_name = 'Kareem Abdul-Jabbar' AND has_competitive_games)
        AND game_type = 'Regular Season'
)

{{ nba_golden_check() }}
