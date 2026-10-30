"""Application settings loaded from environment variables (pydantic-settings).

Mirrors the variables already defined in the repo-root .env.example plus the
API-specific ones (JWT_SECRET, JWT_EXPIRES_MIN, CORS_ORIGINS, LOG_FORMAT).
"""

from __future__ import annotations

from functools import lru_cache
from typing import Literal

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # Database engine: "sqlserver" (default) or "oracle"
    db_dialect: Literal["sqlserver", "oracle"] = "sqlserver"

    # Oracle connection (only used when DB_DIALECT=oracle). ORACLE_DSN is
    # host:port/service for a local container, or a tnsnames alias for an
    # Autonomous Database wallet. ORACLE_WALLET_DIR, when set, is used as both
    # config_dir and wallet_location.
    oracle_user: str = "CITARI"
    oracle_password: str = ""
    oracle_dsn: str = "localhost:11521/FREEPDB1"
    oracle_schema: str = "CITARI"
    oracle_wallet_dir: str | None = None
    oracle_wallet_password: str | None = None
    oracle_pool_min: int = 1
    oracle_pool_max: int = 5

    # SQL Server connection
    sqlserver_host: str = "localhost"
    sqlserver_port: int = 1433
    sqlserver_user: str = "sa"
    sqlserver_password: str = ""
    sqlserver_db: str = "citari"
    sqlserver_driver: str = "ODBC Driver 18 for SQL Server"

    # Auth
    jwt_secret: str = "change-me"
    jwt_algorithm: str = "HS256"
    jwt_expires_min: int = 60

    # HTTP
    cors_origins: str = "http://localhost:3000"

    # Logging: "dev" or "json" (default)
    log_format: str = "json"

    @property
    def cors_origin_list(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    @property
    def connection_string(self) -> str:
        return (
            f"DRIVER={{{self.sqlserver_driver}}};"
            f"SERVER={self.sqlserver_host},{self.sqlserver_port};"
            f"DATABASE={self.sqlserver_db};"
            f"UID={self.sqlserver_user};"
            f"PWD={self.sqlserver_password};"
            "TrustServerCertificate=yes;"
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()
