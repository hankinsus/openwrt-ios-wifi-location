"""Expected-difference follow-ups: pre-iOS 17 restore and clear command family."""

from __future__ import annotations

from ios_wifi_loc.session import (
    Outcome,
    clear_location,
    pending_desired_targets,
    pre17_location_held,
    remember_desired_target,
    resolve_clear_profile,
    resolve_set_profile,
    resume_desired_targets,
)
from ios_wifi_loc.shortcut import shortcut_clear, shortcut_set
from ios_wifi_loc.state import StateStore
from ios_wifi_loc.web_page import render_page

UDID = "00008150-001A218E3A123801"
UDID_IOS = "0123456789abcdef0123456789abcdef01234567"
LAT = "35.6812"
LON = "139.7671"


class _Ok:
    ok = True
    error = None
    timed_out = False
    returncode = 0
    stderr = ""
    stdout = ""


def _select(store: StateStore, udid: str = UDID, *, host: str = "192.0.2.10") -> None:
    data = store.load()
    data["selected"] = {
        "udid": udid,
        "transport": "mobdev2",
        "host": host,
        "connection": "wifi",
    }
    store.save(data)


def _session(store: StateStore, udid: str, **fields: object) -> None:
    data = store.load()
    sessions = dict(data.get("sessions") or {})
    sessions[udid] = {"udid": udid, **fields}
    data["sessions"] = sessions
    store.save(data)


def test_page_profile_uses_version_or_recorded_family_before_ios17_default():
    html = render_page("csrf", no_auth=True)
    start = html.index("function profileFor()")
    body = html[start:html.index("async function setLocation")]
    assert "deviceVersion(" in body
    assert "versionMajor(" in body
    assert 'major < 17 ? "pre17" : "ios17"' in body
    assert "deviceCommandProfile(" in body
    assert body.strip().endswith('return "ios17";\n}')


def test_pre17_restore_does_not_repeat_a_finished_set(tmp_path):
    store = StateStore(tmp_path / "state")
    remember_desired_target(
        store,
        udid=UDID,
        lat=LAT,
        lon=LON,
        profile="pre17",
        transport="mobdev2",
        host="192.0.2.10",
    )
    _session(store, UDID, profile="pre17", latitude=LAT, longitude=LON, holding=False, pid=None)
    data = store.load()
    item = data["desired_targets"][UDID]
    assert pre17_location_held(item, data["sessions"][UDID]) is True
    assert pending_desired_targets(store) == []

    called = []

    def apply(item):
        called.append(dict(item))
        return Outcome(True, "SET_RETURNED", 0, "ok")

    results = resume_desired_targets(store, "pymobiledevice3", apply=apply, timeout=1, grace=0.2)
    assert results and results[0]["action"] == "already_holding"
    assert called == []

    # Same coordinates with trailing zeros still count as already applied.
    _session(store, UDID, profile="pre17", latitude="35.681200", longitude="139.767100", holding=False, pid=None)
    called.clear()
    results = resume_desired_targets(store, "pymobiledevice3", apply=apply, timeout=1, grace=0.2)
    assert results[0]["action"] == "already_holding"
    assert called == []


def test_pre17_restore_runs_once_when_the_session_has_no_coordinates(tmp_path):
    store = StateStore(tmp_path / "state")
    remember_desired_target(store, udid=UDID, lat=LAT, lon=LON, profile="pre17", transport="mobdev2")
    called = []

    def apply(item):
        called.append(item["profile"])
        return Outcome(True, "SET_RETURNED", 0, "ok")

    results = resume_desired_targets(store, "pymobiledevice3", apply=apply, timeout=1, grace=0.2)
    assert results and results[0]["action"] == "resumed"
    assert called == ["pre17"]


def test_ios17_without_holder_is_still_pending(tmp_path):
    store = StateStore(tmp_path / "state")
    remember_desired_target(store, udid=UDID_IOS, lat=LAT, lon=LON, profile="ios17", transport="mobdev2")
    _session(store, UDID_IOS, profile="ios17", latitude=LAT, longitude=LON, holding=False, pid=None)
    assert pending_desired_targets(store)
    called = []

    def apply(item):
        called.append(item["udid"])
        return Outcome(True, "SET_HOLDING", 0, "ok")

    results = resume_desired_targets(store, "pymobiledevice3", apply=apply, timeout=1, grace=0.2)
    assert results[0]["action"] == "resumed"
    assert called == [UDID_IOS]


def test_clear_uses_recorded_pre17_even_if_caller_says_ios17(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    remember_desired_target(store, udid=UDID, lat=LAT, lon=LON, profile="pre17", transport="mobdev2", host="192.0.2.10")
    _session(store, UDID, profile="pre17", latitude=LAT, longitude=LON, holding=False, pid=None)
    seen: list[list[str]] = []

    def capture(argv, timeout=None, **kwargs):
        seen.append(list(argv))
        return _Ok()

    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", capture)
    outcome = clear_location(store, "pymobiledevice3", timeout=2, allow_usb=True, profile="ios17")
    assert outcome.ok, (outcome.code, outcome.summary)
    assert outcome.details.get("profile") == "pre17"
    assert seen
    assert "dvt" not in seen[0]
    assert "--tunnel" not in seen[0]
    assert seen[0][1:4] == ["developer", "simulate-location", "clear"]


def test_clear_uses_desired_pre17_profile_after_tombstone(tmp_path, monkeypatch):
    """Desired family is read before forget, so a tombstone cannot hide it."""
    store = StateStore(tmp_path / "state")
    _select(store)
    remember_desired_target(store, udid=UDID, lat=LAT, lon=LON, profile="pre17", transport="mobdev2", host="192.0.2.10")
    seen: list[list[str]] = []
    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", lambda argv, timeout=None, **kwargs: seen.append(list(argv)) or _Ok())
    outcome = clear_location(store, "pymobiledevice3", timeout=2, allow_usb=True, profile="ios17")
    assert outcome.ok, (outcome.code, outcome.summary)
    assert outcome.details.get("profile") == "pre17"
    assert seen and "dvt" not in seen[0] and "--tunnel" not in seen[0]


def test_clear_without_session_uses_stored_version_when_profile_omitted(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    data = store.load()
    data["device_names"] = {UDID: {"product_version": "15.8.8"}}
    store.save(data)
    assert resolve_clear_profile(store.load(), UDID, None) == "pre17"
    assert resolve_clear_profile(store.load(), UDID, "ios17") == "ios17"
    seen: list[list[str]] = []

    def capture(argv, timeout=None, **kwargs):
        seen.append(list(argv))
        return _Ok()

    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", capture)
    outcome = clear_location(store, "pymobiledevice3", timeout=2, allow_usb=True, profile=None)
    assert outcome.ok, (outcome.code, outcome.summary)
    assert outcome.details.get("profile") == "pre17"
    assert "dvt" not in seen[0]
    assert "--tunnel" not in seen[0]


def test_clear_auto_profile_follows_session_not_the_word_auto(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    _select(store)
    _session(store, UDID, profile="pre17", latitude=LAT, longitude=LON, holding=False, pid=None)
    seen: list[list[str]] = []
    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", lambda argv, timeout=None, **kwargs: seen.append(list(argv)) or _Ok())
    outcome = clear_location(store, "pymobiledevice3", timeout=2, allow_usb=True, profile="auto")
    assert outcome.ok, (outcome.code, outcome.summary)
    assert outcome.details.get("profile") == "pre17"
    assert "dvt" not in seen[0]


def test_set_profile_keeps_explicit_and_known_pre17():
    data = {
        "selected": {"udid": UDID, "product_version": "16.7.1"},
        "device_names": {UDID: {"product_version": "16.7.1"}},
        "sessions": {},
        "desired_targets": {},
    }
    assert resolve_set_profile(data, UDID, None) == "pre17"
    assert resolve_set_profile(data, UDID, "auto") == "pre17"
    assert resolve_set_profile(data, UDID, "ios17") == "ios17"
    unknown = {"selected": {"udid": UDID_IOS}, "sessions": {}, "desired_targets": {}, "device_names": {}}
    assert resolve_set_profile(unknown, UDID_IOS, None) == "ios17"
    assert resolve_set_profile(unknown, UDID_IOS, "auto") == "auto"


def test_shortcut_omitted_profile_follows_known_pre17(tmp_path, monkeypatch):
    store = StateStore(tmp_path / "state")
    data = store.load()
    data["selected"] = {"udid": UDID, "transport": "mobdev2", "host": "192.0.2.10", "connection": "wifi", "name": "iPhone"}
    data["device_names"] = {UDID: {"name": "iPhone", "product_version": "16.7.1"}}
    data["discovery"] = [
        {"udid": UDID, "transport": "mobdev2", "host": "192.0.2.10", "connection": "wifi", "product_version": "16.7.1"}
    ]
    store.save(data)
    seen: list[list[str]] = []

    def capture(argv, timeout=None, **kwargs):
        seen.append(list(argv))
        return _Ok()

    monkeypatch.setattr("ios_wifi_loc.session.query_tunneld", lambda: {"reachable": False, "tunnels": []})
    monkeypatch.setattr("ios_wifi_loc.session.run", capture)
    outcome = shortcut_set(store, "pymobiledevice3", {"lat": LAT, "lon": LON}, timeout=2, grace=0.2)
    assert outcome["ok"] is True, outcome
    assert seen and "dvt" not in seen[0] and "--tunnel" not in seen[0]
    assert seen[0][1:4] == ["developer", "simulate-location", "set"]

    seen.clear()
    cleared = shortcut_clear(store, "pymobiledevice3", {}, timeout=2)
    assert cleared["ok"] is True, cleared
    assert seen and "dvt" not in seen[0]
    assert seen[0][1:4] == ["developer", "simulate-location", "clear"]
