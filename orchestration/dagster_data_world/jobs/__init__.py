from dagster import AssetSelection, define_asset_job

from dagster_data_world.jobs.lake_maintenance import lake_maintenance_job  # noqa: F401 — re-exported

spotify_pipeline_job = define_asset_job(
    name="spotify_pipeline",
    selection=AssetSelection.groups("spotify_ingest") | AssetSelection.groups("spotify_dbt"),
    description="Ingest Spotify API data then run dbt staging + mart models",
)

statsbomb_pipeline_job = define_asset_job(
    name="statsbomb_pipeline",
    selection=(
        AssetSelection.groups("statsbomb_ingest") | AssetSelection.groups("statsbomb_dbt")
    ),
    description="Incrementally ingest StatsBomb open data then run dbt staging + mart models",
)

crypto_dbt_job = define_asset_job(
    name="crypto_dbt",
    selection=AssetSelection.groups("crypto_dbt"),
    description="Run dbt staging + OHLCV mart models over raw crypto trades",
)

nba_pipeline_job = define_asset_job(
    name="nba_pipeline",
    selection=(
        AssetSelection.groups("nba_ingest")
        | AssetSelection.groups("nba_dbt")
        | AssetSelection.groups("nba_downstream")
    ),
    description=(
        "Full-replace ingest of the Kaggle NBA dataset, run dbt staging + mart models "
        "(golden questions included), then refresh nao's context and the field guide "
        "and ask Cube the golden questions"
    ),
)
