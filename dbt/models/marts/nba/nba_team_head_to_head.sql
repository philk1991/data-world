-- All-time matchup record, one row per ordered (team_id, opponent_team_id) pair.
-- Each game contributes one team-perspective row in the source, so a team's row
-- against an opponent is its record directly; the reverse matchup is a separate
-- row. Restricted to competitive meetings (Regular Season, Playoffs, Play-in
-- Tournament and NBA Cup Final) to exclude preseason and All-Star exhibitions.
-- Join nba_team_dim on either id for team names. The point totals let rows be
-- combined (e.g. a team against a whole conference): every competitive game has
-- both scores, so each average is its total over games_played.
WITH team_box AS (
    SELECT *
    FROM
        {{ ref('stg_nba_team_statistics') }}
),

matchups AS (
    SELECT
        team_id,
        opponent_team_id,
        game_id,
        game_date,
        is_win,
        team_score,
        opponent_score
    FROM
        team_box
    WHERE
        game_type IN {{ nba_competitive_game_types() }}
        AND opponent_team_id IS NOT NULL
)

SELECT
    team_id,
    opponent_team_id,
    COUNT(DISTINCT game_id) AS games_played,
    COUNT(CASE WHEN is_win THEN 1 END) AS wins,
    COUNT(CASE WHEN is_win = FALSE THEN 1 END) AS losses,
    COUNT(CASE WHEN is_win THEN 1 END)::DOUBLE
    / NULLIF(COUNT(CASE WHEN is_win IS NOT NULL THEN 1 END), 0) AS win_pct,
    SUM(team_score) AS total_points_for,
    SUM(opponent_score) AS total_points_against,
    AVG(team_score) AS avg_points_for,
    AVG(opponent_score) AS avg_points_against,
    AVG(team_score - opponent_score) AS avg_point_margin,
    MIN(game_date) AS first_meeting_date,
    MAX(game_date) AS last_meeting_date
FROM
    matchups
GROUP BY
    team_id, opponent_team_id
ORDER BY
    games_played DESC
