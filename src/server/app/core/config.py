from pathlib import Path

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="GAME_API_", env_file=".env", extra="ignore"
    )

    host: str = "127.0.0.1"
    port: int = Field(default=8000, ge=1, le=65535)
    reload: bool = False

    central_dsn: SecretStr = SecretStr("postgresql://localhost:5432/game_platform")
    eu_dsn: SecretStr = SecretStr("postgresql://localhost:5433/game_platform")
    as_dsn: SecretStr = SecretStr("postgresql://localhost:5434/game_platform")
    us_dsn: SecretStr = SecretStr("postgresql://localhost:5435/game_platform")
    pool_size: int = Field(default=4, ge=1, le=20)
    connect_timeout: int = Field(default=3, ge=1, le=30)
    pool_timeout: float = Field(default=5, gt=0, le=60)
    statement_timeout_ms: int = Field(default=10000, ge=100, le=120000)
    exchange_timeout_ms: int = Field(default=45000, ge=1000, le=180000)
    static_dir: Path | None = None


settings = Settings()
