from pathlib import Path
from typing import Any

from glom import glom
from yaml import safe_load


class Config:
    config_filename = Path.cwd() / "config/dev.yaml"
    _config: dict[str, Any] = {}

    @classmethod
    def configuration(cls) -> dict[str, Any]:
        if not cls._config:
            cls._config = safe_load(cls.config_filename.open("r", encoding="utf-8"))

        return cls._config

    @classmethod
    def value_for(cls, key: str, default: Any = "") -> Any:
        """Supports dot notation for nested keys like 'test-profiles.debug.url'"""

        return glom(cls.configuration(), key, default=default)
