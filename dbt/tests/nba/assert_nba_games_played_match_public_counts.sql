-- Reference check: 2025-26 regular-season games played as ESPN and Land of
-- Basketball give them (checked 17 Nov 2026). Each player has one 0-minute,
-- all-zero box-score line. Doncic, Horford, Sensabaugh and Finney-Smith have
-- no play-by-play event in that game (a DNP, not counted); Olynyk, Richards and
-- Bradley were subbed in for zero seconds (counted). Returns each player whose
-- count differs.
WITH season_stats AS (
    SELECT *
    FROM
        {{ ref('nba_player_season_stats') }}
),

expected AS (
    SELECT *
    FROM (
        VALUES
        (1629029, 'Luka Doncic', 64),
        (201143, 'Al Horford', 45),
        (1641729, 'Brice Sensabaugh', 75),
        (1627827, 'Dorian Finney-Smith', 37),
        (203482, 'Kelly Olynyk', 42),
        (1630208, 'Nick Richards', 48),
        (1628396, 'Tony Bradley', 41)
    ) AS t (person_id, player_name, games_played)
)

SELECT
    e.person_id,
    e.player_name,
    e.games_played AS expected_games_played,
    s.games_played
FROM
    expected e
LEFT JOIN
    season_stats s
    ON
        e.person_id = s.person_id
        AND s.season_start_year = 2025
        AND s.game_type = 'Regular Season'
WHERE
    s.games_played IS DISTINCT FROM e.games_played
