from dagster import Definitions, EnvVar
from dagster_dbt import DbtCliResource

from dagster_data_world.assets import (
    raw_spotify_top_artists,
    raw_spotify_top_tracks,
    raw_spotify_recently_played,
    raw_sb_competitions,
    raw_sb_matches,
    raw_sb_events,
    raw_sb_lineups,
    nba_assets,
    all_dbt_assets,
    dbt_project,
    nao_nba_context,
    nba_metrics_field_guide,
    cube_answers_golden_questions,
)
from dagster_data_world.resources import LakeResource, SpotifyClientResource
from dagster_data_world.jobs import (
    spotify_pipeline_job,
    statsbomb_pipeline_job,
    crypto_dbt_job,
    nba_pipeline_job,
    lake_maintenance_job,
)
from dagster_data_world.schedules import (
    spotify_daily_schedule,
    statsbomb_weekly_schedule,
    nba_daily_schedule,
    lake_maintenance_weekly_schedule,
)
from dagster_data_world.sensors.crypto_sensor import crypto_new_data_sensor
from dagster_data_world.constants import DBT_PROJECT_DIR

defs = Definitions(
    assets=[
        raw_spotify_top_artists,
        raw_spotify_top_tracks,
        raw_spotify_recently_played,
        raw_sb_competitions,
        raw_sb_matches,
        raw_sb_events,
        raw_sb_lineups,
        *nba_assets,
        all_dbt_assets,
        nao_nba_context,
        nba_metrics_field_guide,
    ],
    asset_checks=[cube_answers_golden_questions],
    resources={
        "lake": LakeResource(),
        "spotify": SpotifyClientResource(
            client_id=EnvVar("SPOTIFY_CLIENT_ID"),
            client_secret=EnvVar("SPOTIFY_CLIENT_SECRET"),
        ),
        "dbt": DbtCliResource(
            project_dir=dbt_project,
            profiles_dir=str(DBT_PROJECT_DIR),
        ),
    },
    jobs=[spotify_pipeline_job, statsbomb_pipeline_job, crypto_dbt_job, nba_pipeline_job, lake_maintenance_job],
    schedules=[spotify_daily_schedule, statsbomb_weekly_schedule, nba_daily_schedule, lake_maintenance_weekly_schedule],
    sensors=[crypto_new_data_sensor],
)
