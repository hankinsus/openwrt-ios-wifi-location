"""pre17 simulate-location stays until clear, so restore must not re-set it."""

from __future__ import annotations

import json
import threading
import time

from ios_wifi_loc import __version__
from ios_wifi_loc.runner import CommandResult, HolderProcessCounts
from ios_wifi_loc.service import Console, watch_connection
from ios_wifi_loc.session import (
    clear_location,
    note_pre17_applied,
    pending_desired_targets,
    pre17_set_is_holding,
    remember_desired_target,
    reset_pre17_hold_state,
    restore_desired_loop,
    resume_desired_targets,
    set_location,
)
from ios_wifi_loc.state import StateStore
from ios_wifi_loc.upstream import bonjour_presence_argv
from ios_wifi_loc.web_page import render_page

UDID = "17d53308c7d4237c1f09aadc6458baefde615e45"
LAT = "35.6812"
LON = "139.7671"


def test_version_is_0522():
    assert __version__ == "0.5.22"
    html = render_page("csrf", no_auth=True, platform="")
    assert "<title>WiFi 虚拟定位</title>" in html
    assert "WiFi 虚拟定位 · v0.5.22" in html
    assert "v0.5.21" not in html


def test_bonjour_presence_probe_is_not_a_location_command():
    argv = bonjour_presence_argv("pymobiledevice3", 3)
    assert argv == ["pymobiledevice3", "bonjour", "mobdev2", "--timeout", "3"]
    assert "simulate-location" not in argv
    assert "dvt" not in argv


def _select(store: StateStore, *, profile: str = "pre17") -> None:
    data = store.load()
    data["selected"] = {
        "udid": UDID,
        "transport": "mobdev2",
        "host": "192.0.2.10",
        "connection": "wifi",
        "name": "iPhone",
        "product_version": "15.8.8" if profile == "pre17" else "18.6.1",
    }
    store.save(data)


class _Script:
    def __init__(self) -> None:
        self.calls: list[list[str]] = []
        self.browse: list[dict] | None = None
        self.browse_timeout = False


def _arm(monkeypatch) -> _Script:
    script = _Script()

    def fake_run(argv, timeout=20, env=None):
        script.calls.append(list(argv))
        if "bonjour" in argv:
            if script.browse_timeout:
                return CommandResult(list(argv), None, "", "", True, 0.01, "timeout")
            body = "[]" if script.browse is None else json.dumps(script.browse)
            return CommandResult(list(argv), 0, body, "", False, 0.01, None)
        return CommandResult(list(argv), 0, "", "", False, 0.01, None)

    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", fake_run)
    monkeypatch.setattr(
        "ios_wifi_loc.session.holder_process_counts",
        lambda **_kwargs: HolderProcessCounts([], []),
    )
    return script


def _sets(script: _Script) -> list[list[str]]:
    return [argv for argv in script.calls if "simulate-location" in argv and "set" in argv]


def _set_pre17(store: StateStore) -> None:
    outcome = set_location(
        store,
        "pymobiledevice3",
        latitude=LAT,
        longitude=LON,
        profile="pre17",
        timeout=2,
        grace=0.2,
        foreground=False,
        allow_usb=True,
        allow_legacy=False,
    )
    assert outcome.ok, (outcome.code, outcome.summary)
    assert outcome.code == "SET_RETURNED"
    assert "dvt" not in (outcome.details.get("profile") or "")


def test_successful_pre17_set_is_not_endlessly_pending(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    script = _arm(monkeypatch)
    _set_pre17(store)
    assert len(_sets(script)) == 1
    assert "dvt" not in _sets(script)[0]
    session = store.load()["sessions"][UDID]
    assert session["profile"] == "pre17"
    assert session["pid"] is None
    assert session["holding"] is True
    assert session["latitude"] == LAT
    assert pending_desired_targets(store) == []

    again = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert again and again[0]["action"] == "already_holding"
    assert len(_sets(script)) == 1

    loops = {"n": 0}
    original = resume_desired_targets

    def counting(*args, **kwargs):
        loops["n"] += 1
        return original(*args, **kwargs)

    monkeypatch.setattr("ios_wifi_loc.session.resume_desired_targets", counting)
    stop = threading.Event()
    thread = threading.Thread(
        target=restore_desired_loop,
        args=(stop, store, "pymobiledevice3"),
        kwargs={"timeout": 2, "grace": 0.2, "interval": 0.05},
        daemon=True,
    )
    thread.start()
    deadline = time.monotonic() + 2
    while time.monotonic() < deadline and loops["n"] < 1:
        time.sleep(0.02)
    assert loops["n"] >= 1
    time.sleep(0.35)
    stop.set()
    thread.join(timeout=2)
    assert not thread.is_alive()
    assert loops["n"] == 1, "restore loop kept waking a pre17 target that is already set"
    assert len(_sets(script)) == 1


def test_pre17_restart_resumes_once(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    script = _arm(monkeypatch)
    _set_pre17(store)
    assert len(_sets(script)) == 1

    # A new service process does not keep the in-memory "already set" map.
    reset_pre17_hold_state()
    assert pending_desired_targets(store)

    first = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert first and first[0]["action"] == "resumed" and first[0]["ok"]
    assert len(_sets(script)) == 2
    assert pending_desired_targets(store) == []

    second = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert second and second[0]["action"] == "already_holding"
    assert len(_sets(script)) == 2


def test_pre17_wifi_loss_waits_and_return_resumes_once(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    script = _arm(monkeypatch)
    _set_pre17(store)
    item = {"udid": UDID, "profile": "pre17", "lat": LAT, "lon": LON}
    session = store.load()["sessions"][UDID]
    assert pre17_set_is_holding(item, session)

    from ios_wifi_loc.session import probe_pre17_presence

    script.browse = []
    probe_pre17_presence(store, "pymobiledevice3", timeout=2)
    still = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert still and still[0]["action"] == "already_holding"
    assert len(_sets(script)) == 1
    assert all("simulate-location" not in argv for argv in script.calls[1:])

    probe_pre17_presence(store, "pymobiledevice3", timeout=2)
    assert not pre17_set_is_holding(item, session)
    assert pending_desired_targets(store)
    waiting = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert waiting and waiting[0]["action"] == "waiting_for_wifi"
    assert len(_sets(script)) == 1

    script.browse = [{"UniqueDeviceID": UDID, "ip": "192.0.2.10", "DeviceName": "iPhone", "ProductVersion": "15.8.8"}]
    probe_pre17_presence(store, "pymobiledevice3", timeout=2)
    restored = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert restored and restored[0]["action"] == "resumed" and restored[0]["ok"]
    assert len(_sets(script)) == 2
    assert "dvt" not in _sets(script)[-1]
    held = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert held and held[0]["action"] == "already_holding"
    assert len(_sets(script)) == 2
    assert pending_desired_targets(store) == []


def test_pre17_browse_timeout_does_not_drop_the_hold(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    script = _arm(monkeypatch)
    _set_pre17(store)
    script.browse_timeout = True
    from ios_wifi_loc.session import probe_pre17_presence

    probe_pre17_presence(store, "pymobiledevice3", timeout=2)
    probe_pre17_presence(store, "pymobiledevice3", timeout=2)
    result = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert result and result[0]["action"] == "already_holding"
    assert len(_sets(script)) == 1


def test_clear_forgets_pre17_hold_so_a_new_target_sets_again(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    script = _arm(monkeypatch)
    _set_pre17(store)
    cleared = clear_location(store, "pymobiledevice3", timeout=2, allow_usb=True, profile="pre17")
    assert cleared.ok, (cleared.code, cleared.summary)
    assert resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2) == []

    remember_desired_target(
        store,
        udid=UDID,
        lat=LAT,
        lon=LON,
        profile="pre17",
        transport="mobdev2",
        host="192.0.2.10",
    )
    resumed = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert resumed and resumed[0]["action"] == "resumed"
    assert len(_sets(script)) == 2
    again = resume_desired_targets(store, "pymobiledevice3", timeout=2, grace=0.2)
    assert again and again[0]["action"] == "already_holding"
    assert len(_sets(script)) == 2


def test_ios17_without_a_holder_is_still_not_sticky(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store, profile="ios17")
    _arm(monkeypatch)
    remember_desired_target(
        store,
        udid=UDID,
        lat=LAT,
        lon=LON,
        profile="ios17",
        transport="mobdev2",
        host="192.0.2.10",
    )
    called: list[str] = []

    from ios_wifi_loc.session import Outcome

    def apply_outcome(item):
        called.append(item["profile"])
        return Outcome(True, "SET_HOLDING", 0, "ok", {"udid": item["udid"]})

    first = resume_desired_targets(store, "pymobiledevice3", apply=apply_outcome, timeout=1, grace=0.2)
    second = resume_desired_targets(store, "pymobiledevice3", apply=apply_outcome, timeout=1, grace=0.2)
    assert first and first[0]["action"] == "resumed"
    assert second and second[0]["action"] == "resumed"
    assert called == ["ios17", "ios17"]
    assert pending_desired_targets(store)
    # A successful pre17 note must not make an iOS 17+ target look held.
    note_pre17_applied(UDID, LAT, LON)
    third = resume_desired_targets(store, "pymobiledevice3", apply=apply_outcome, timeout=1, grace=0.2)
    assert third and third[0]["action"] == "resumed"
    assert called == ["ios17", "ios17", "ios17"]


def test_watch_probes_pre17_after_startup_and_not_instead_of_it(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "startup")
    _select(store)
    note_pre17_applied(UDID, LAT, LON)
    remember_desired_target(
        store,
        udid=UDID,
        lat=LAT,
        lon=LON,
        profile="pre17",
        transport="mobdev2",
        host="192.0.2.10",
    )
    events: list[str] = []
    monkeypatch.setattr("ios_wifi_loc.service.status", lambda _store: None)
    monkeypatch.setattr("ios_wifi_loc.service.resume_desired_targets", lambda *_args, **_kwargs: [])
    monkeypatch.setattr("ios_wifi_loc.service.probe_pre17_presence", lambda *_args, **_kwargs: events.append("probe"))
    console = Console(store, "pymobiledevice3", "secret", require_auth=False, restore=True)
    stop = threading.Event()

    def stop_after_refresh(*_args, **_kwargs):
        events.append("refresh")
        stop.set()

    monkeypatch.setattr("ios_wifi_loc.service.refresh_devices", stop_after_refresh)
    thread = threading.Thread(target=watch_connection, args=(stop, console), kwargs={"interval": 0.05}, daemon=True)
    thread.start()
    thread.join(timeout=2)
    assert not thread.is_alive()
    assert events == ["refresh"]

    idle = StateStore(tmp_path / "idle")
    note_pre17_applied(UDID, LAT, LON)
    remember_desired_target(
        store=idle,
        udid=UDID,
        lat=LAT,
        lon=LON,
        profile="pre17",
        transport="mobdev2",
        host="192.0.2.10",
    )
    seen: list[str] = []
    monkeypatch.setattr("ios_wifi_loc.service.probe_pre17_presence", lambda *_args, **_kwargs: seen.append("probe"))
    monkeypatch.setattr("ios_wifi_loc.service.refresh_devices", lambda *_args, **_kwargs: seen.append("refresh"))
    idle_console = Console(idle, "pymobiledevice3", "secret", require_auth=False, restore=True)
    idle_stop = threading.Event()
    idle_thread = threading.Thread(
        target=watch_connection,
        args=(idle_stop, idle_console),
        kwargs={"interval": 0.05},
        daemon=True,
    )
    idle_thread.start()
    deadline = time.monotonic() + 2
    while time.monotonic() < deadline and "probe" not in seen:
        time.sleep(0.02)
    idle_stop.set()
    idle_thread.join(timeout=2)
    assert "probe" in seen
    assert "refresh" not in seen
