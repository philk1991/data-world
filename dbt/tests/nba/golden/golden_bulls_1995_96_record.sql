-- Golden question bulls_1995_96_record: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        s.wins,
        s.losses
    FROM
        {{ ref('nba_team_season_summary') }} s
    INNER JOIN
        {{ ref('nba_team_seasons_dim') }} t
        ON s.team_id = t.team_id AND s.season_start_year = t.season_start_year
    WHERE
        t.team_name = 'Bulls'
        AND s.season_start_year = 1995
)

{{ nba_golden_check() }}
