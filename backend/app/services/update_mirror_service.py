"""Keeps a copy of the newest LiteRetail installer on the Main PC, for every PC's app to update from.

The vendor publishes electron-builder's output to UPDATE_FEED_URL, for two installers:
  latest.yml   + LiteRetail-Setup-<version>.exe (+ .blockmap)          the full Main PC installer
  counter.yml  + LiteRetail-Counter-Setup-<version>.exe (+ .blockmap)  the small counter-only installer (optional)
sync() runs on the scheduler: when a .yml names a version not copied yet, it downloads that installer, checks it
against the SHA-512 in the .yml, and only then puts the .yml in place. So the apps (electron-updater, generic
provider at <apiUrl>/updates; the Main PC reads latest.yml, counters counter.yml) never see a version whose files
are incomplete. Counter PCs therefore update over the store LAN, without internet.
"""
from __future__ import annotations

import base64
import hashlib
import json
import logging
import os
import re
from datetime import datetime, timezone
from pathlib import Path

import requests
from flask import current_app

from app.utils.paths import data_dir

logger = logging.getLogger(__name__)

TIMEOUT = 30  # seconds per request; the installer itself streams for as long as it takes
LATEST = "latest.yml"
# The counter-only installer's channel (electron-builder.counter.yml). Optional: an older feed has none.
COUNTER = "counter.yml"
STATUS = "status.json"
# Only these names are ever written or served (no paths: latest.yml can't make us write elsewhere).
SAFE_NAME = re.compile(r"^[A-Za-z0-9._-]+\.(exe|blockmap)$")


def updates_dir() -> Path:
    path = Path(current_app.config.get("UPDATE_DIR") or data_dir() / "updates")
    path.mkdir(parents=True, exist_ok=True)
    return path


def parse_latest(text: str) -> dict:
    """version / path / sha512 from electron-builder's latest.yml (top-level keys only; no YAML library needed)."""
    out = {}
    for key in ("version", "path", "sha512"):
        m = re.search(rf"^{key}:\s*['\"]?([^'\"\r\n]+?)['\"]?\s*$", text, re.MULTILINE)
        if m:
            out[key] = m.group(1)
    if set(out) != {"version", "path", "sha512"}:
        raise ValueError("latest.yml is missing version, path or sha512.")
    if not SAFE_NAME.match(out["path"]):
        raise ValueError(f"latest.yml names an unexpected file: {out['path']!r}")
    return out


def status() -> dict:
    """What the mirror holds now and how the last check went."""
    try:
        return json.loads((updates_dir() / STATUS).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {"version": None, "checked_at": None, "error": None}


def sync() -> str | None:
    """Copies a new version if the feed has one. Returns the Main PC version now served (None = nothing yet)."""
    feed = (current_app.config.get("UPDATE_FEED_URL") or "").rstrip("/")
    if not feed:
        return None
    folder = updates_dir()
    state = status()
    try:
        latest = _sync_channel(feed, folder, LATEST, state.get("version"))
        state["version"], state["error"] = latest["version"], None
        keep = {LATEST, STATUS, *_files(latest)}
        # The counter installer is extra: if it fails, the Main PC version above still counts, and counters keep
        # the counter version already here.
        try:
            counter = _sync_channel(feed, folder, COUNTER, state.get("counter_version"), optional=True)
            state["counter_version"] = counter["version"] if counter else None
            if counter:
                keep |= {COUNTER, *_files(counter)}
        except Exception as exc:  # noqa: BLE001
            logger.warning("Counter update check failed: %s", exc)
            state["error"] = f"counter installer: {exc}"
            keep |= _files_on_disk(folder, COUNTER)
        _remove_old(folder, keep)
    except Exception as exc:  # noqa: BLE001 - a failed check is retried next time; the old copy stays served
        logger.warning("Update check failed: %s", exc)
        state["error"] = str(exc)
    state.setdefault("version", None)
    state["checked_at"] = datetime.now(timezone.utc).isoformat()
    _replace(folder / STATUS, json.dumps(state).encode("utf-8"))
    return state["version"]


def _sync_channel(feed: str, folder: Path, name: str, known: str | None, optional: bool = False) -> dict | None:
    """Brings one channel (latest.yml / counter.yml) up to date. None = an optional channel the feed doesn't have."""
    resp = requests.get(f"{feed}/{name}", timeout=TIMEOUT)
    if optional and resp.status_code == 404:
        return None
    resp.raise_for_status()
    text = resp.text
    info = parse_latest(text)
    if info["version"] != known or not (folder / info["path"]).exists() or not (folder / name).exists():
        _download(f"{feed}/{info['path']}", folder / info["path"], info["sha512"])
        _download(f"{feed}/{info['path']}.blockmap", folder / f"{info['path']}.blockmap", None, optional=True)
        _replace(folder / name, text.encode("utf-8"))  # last: the version is complete now
        logger.info("Update %s (%s) copied from %s", info["version"], name, feed)
    return info


def _files(info: dict) -> set[str]:
    return {info["path"], f"{info['path']}.blockmap"}


def _files_on_disk(folder: Path, name: str) -> set[str]:
    """The files a .yml already served here names, so a failed check never removes them."""
    try:
        return {name, *_files(parse_latest((folder / name).read_text(encoding="utf-8")))}
    except (OSError, ValueError):
        return set()


def _download(url: str, dest: Path, sha512_b64: str | None, optional: bool = False) -> None:
    part = dest.with_name(dest.name + ".part")
    digest = hashlib.sha512()
    with requests.get(url, stream=True, timeout=TIMEOUT) as resp:
        if optional and resp.status_code == 404:
            return
        resp.raise_for_status()
        with part.open("wb") as f:
            for chunk in resp.iter_content(chunk_size=1 << 20):
                f.write(chunk)
                digest.update(chunk)
    if sha512_b64 is not None and base64.b64encode(digest.digest()).decode() != sha512_b64:
        part.unlink(missing_ok=True)
        raise ValueError(f"{dest.name}: downloaded file does not match the SHA-512 in latest.yml.")
    os.replace(part, dest)


def _replace(dest: Path, data: bytes) -> None:
    tmp = dest.with_name(dest.name + ".tmp")
    tmp.write_bytes(data)
    os.replace(tmp, dest)


def _remove_old(folder: Path, keep: set[str]) -> None:
    for f in folder.iterdir():
        if f.is_file() and f.name not in keep:
            f.unlink(missing_ok=True)
