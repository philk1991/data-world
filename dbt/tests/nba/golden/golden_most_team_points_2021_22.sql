-- Golden question most_team_points_2021_22: the question and expected answer are in nba_golden_questions.yml.
WITH answer AS (
    SELECT
        t.team_name AS team,
        s.total_points_for AS points
    FROM
        {{ ref('nba_team_season_summary') }} s
    INNER JOIN
        {{ ref('nba_team_seasons_dim') }} t
        ON s.team_id = t.team_id AND s.season_start_year = t.season_start_year
    WHERE
        s.season_start_year = 2021
    ORDER BY
        s.total_points_for DESC
    LIMIT 1
)

{{ nba_golden_check() }}
