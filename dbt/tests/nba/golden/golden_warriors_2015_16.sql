-- Golden question warriors_2015_16: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        a.wins,
        a.losses,
        a.offensive_rating,
        a.defensive_rating,
        a.pace
    FROM
        {{ ref('nba_team_advanced_profile') }} a
    INNER JOIN
        {{ ref('nba_team_seasons_dim') }} t
        ON a.team_id = t.team_id AND a.season_start_year = t.season_start_year
    WHERE
        t.team_name = 'Warriors'
        AND a.season_start_year = 2015
        AND a.game_type = 'Regular Season'
)

{{ nba_golden_check() }}
