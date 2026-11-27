-- Every team in a team-game fact has a row in nba_team_seasons_dim for that
-- season, so names as of the season always resolve: a relationship test on two
-- columns (team_id, season_start_year). nba_game_results is checked for
-- competitive games only: All-Star teams and the international clubs that
-- visit in preseason have no team-season. Returns each orphan key.
WITH team_seasons AS (
    SELECT *
    FROM
        {{ ref('nba_team_seasons_dim') }}
),

team_games AS (
    SELECT *
    FROM
        {{ ref('nba_team_game_stats') }}
),

game_results AS (
    SELECT *
    FROM
        {{ ref('nba_game_results') }}
),

-- Transform
team_keys AS (
    SELECT DISTINCT
        'nba_team_game_stats.team_id' AS fact_column,
        team_id,
        season_start_year
    FROM
        team_games
    UNION ALL
    SELECT DISTINCT
        'nba_team_game_stats.opponent_team_id',
        opponent_team_id,
        season_start_year
    FROM
        team_games
    UNION ALL
    SELECT DISTINCT
        'nba_game_results.home_team_id',
        home_team_id,
        season_start_year
    FROM
        game_results
    WHERE
        game_type IN {{ nba_competitive_game_types() }}
    UNION ALL
    SELECT DISTINCT
        'nba_game_results.away_team_id',
        away_team_id,
        season_start_year
    FROM
        game_results
    WHERE
        game_type IN {{ nba_competitive_game_types() }}
)

SELECT k.*
FROM
    team_keys k
LEFT JOIN
    team_seasons s
    ON
        k.team_id = s.team_id
        AND k.season_start_year = s.season_start_year
WHERE
    s.team_id IS NULL
