"""Device list follows pairing files, and manual add/delete uses contextual labels."""

from __future__ import annotations

from ios_wifi_loc.pairing import import_plist
from ios_wifi_loc.service import Console, remove_managed_device, remove_pairing_file
from ios_wifi_loc.session import add_managed_device, select_device
from ios_wifi_loc.state import StateStore
from ios_wifi_loc.web_page import render_page

UDID_A = "00008150-0015543914F0C01C"
UDID_B = "00008120-001B218E3A123802"
UDID_C = "00008030-001A1D123456789A"
HOST_A = "fe80::1093:44ea:c869:5bd7%br-lan"
HOST_B = "fe80::2%br-lan"
PLIST = b"<?xml version='1.0'?><plist version='1.0'><dict></dict></plist>"


def _console(store: StateStore) -> Console:
    return Console(store, "pymobiledevice3", "secret", require_auth=False, restore=False)


def _import(store: StateStore, udid: str) -> None:
    import_plist(store.directory, f"{udid}.plist", PLIST, runtime_dir=None)


def test_scan_label_replaces_add_device_detection():
    html = render_page("csrf", no_auth=True)
    assert "扫描设备" in html
    assert "添加设备检测" not in html
    assert "未发现设备，请先导入配对文件或点击「扫描设备」" in html
    assert "未发现设备，请点击「扫描设备」" in html


def test_manual_button_labels_depend_on_selected_and_known_host_id():
    html = render_page("csrf", no_auth=True)
    block = html[html.index("function manualAction()") : html.index("function refreshChooseButton()")]
    # Currently selected is checked before "already in the list", so the two
    # delete labels stay distinct: 删除设备 vs 删除此设备.
    assert block.index('if (udid === selected) return {action: "delete", label: "删除设备"}') < block.index(
        'if (known) return {action: "delete", label: "删除此设备"}'
    )
    assert 'return {action: "add", label: "添加设备"}' in block
    assert "选择此设备" not in html
    click = html[html.index('$("choose").onclick') : html.index('$("start").onclick')]
    assert '"/api/devices/delete"' in click
    assert '"/api/devices"' in click
    assert '($("transport") && $("transport").value) || "mobdev2"' in click


def test_deleting_pairing_files_clears_devices_including_selection(tmp_path, monkeypatch):
    monkeypatch.setenv("IOS_WIFI_LOC_LOCKDOWN_DIR", "")
    store = StateStore(tmp_path / "state")
    _import(store, UDID_A)
    _import(store, UDID_B)
    first = _console(store).payload()
    assert {item["udid"] for item in first["devices"]} == {UDID_A, UDID_B}
    assert all(item.get("added_by") == "pairing" for item in first["devices"])

    selected = select_device(
        store,
        udid=UDID_A,
        transport="mobdev2",
        host=HOST_A,
        name="iPhone17 PRO",
        allow_usb=False,
        usbmux_address=None,
    )
    assert selected.ok, selected.summary
    data = store.load()
    data["sessions"] = {
        UDID_A: {
            "udid": UDID_A,
            "host": HOST_A,
            "transport": "mobdev2",
            "latitude": "35.6812",
            "longitude": "139.7671",
            "profile": "ios17",
            "desired": True,
        }
    }
    data["desired_targets"] = {
        UDID_A: {
            "udid": UDID_A,
            "lat": "35.6812",
            "lon": "139.7671",
            "latitude": "35.6812",
            "longitude": "139.7671",
            "enabled": True,
            "profile": "ios17",
        }
    }
    store.save(data)

    remove_pairing_file(store, f"{UDID_A}.plist")
    payload = _console(store).payload()
    assert [item["udid"] for item in payload["devices"]] == [UDID_B]
    assert payload.get("selected") in (None, {})
    assert all(item.get("udid") != UDID_A for item in payload.get("sessions") or [])
    assert all(item.get("udid") != UDID_A or item.get("enabled") is False for item in payload.get("desired_targets") or [])

    remove_pairing_file(store, f"{UDID_B}.plist")
    cleared = _console(store).payload()
    assert cleared["devices"] == []
    assert cleared.get("selected") in (None, {})
    again = _console(store).payload()
    assert again["devices"] == []


def test_system_configuration_delete_keeps_paired_devices(tmp_path, monkeypatch):
    monkeypatch.setenv("IOS_WIFI_LOC_LOCKDOWN_DIR", "")
    store = StateStore(tmp_path / "state")
    _import(store, UDID_A)
    import_plist(store.directory, "SystemConfiguration.plist", PLIST, runtime_dir=None)
    assert _console(store).payload()["devices"][0]["udid"] == UDID_A
    remove_pairing_file(store, "SystemConfiguration.plist")
    payload = _console(store).payload()
    assert [item["udid"] for item in payload["devices"]] == [UDID_A]


def test_manual_add_persists_and_delete_removes_device_and_pairing(tmp_path, monkeypatch):
    monkeypatch.setenv("IOS_WIFI_LOC_LOCKDOWN_DIR", "")
    store = StateStore(tmp_path / "state")
    added = add_managed_device(store, udid=UDID_C, transport=None, host=HOST_B, name=None)
    assert added.ok, added.summary
    payload = _console(store).payload()
    device = next(item for item in payload["devices"] if item["udid"] == UDID_C)
    assert device["added_by"] == "manual"
    assert device["host"] == HOST_B
    assert device["transport"] == "mobdev2"
    assert payload.get("selected") in (None, {})

    _import(store, UDID_C)
    select_device(store, udid=UDID_C, transport="mobdev2", host=HOST_B, name=None, allow_usb=False, usbmux_address=None)
    removed = remove_managed_device(store, UDID_C)
    assert removed.ok, removed.summary
    payload = _console(store).payload()
    assert payload["devices"] == []
    assert payload.get("selected") in (None, {})
    assert payload["pairing"]["count"] == 0


def test_manual_device_survives_unrelated_pairing_deletion(tmp_path, monkeypatch):
    monkeypatch.setenv("IOS_WIFI_LOC_LOCKDOWN_DIR", "")
    store = StateStore(tmp_path / "state")
    assert add_managed_device(store, udid=UDID_C, transport="mobdev2", host=HOST_B).ok
    _import(store, UDID_A)
    listed = _console(store).payload()
    assert {item["udid"] for item in listed["devices"]} == {UDID_A, UDID_C}
    remove_pairing_file(store, f"{UDID_A}.plist")
    left = _console(store).payload()
    assert [item["udid"] for item in left["devices"]] == [UDID_C]
    assert left["devices"][0]["added_by"] == "manual"


def test_saved_pairing_origin_disappears_when_files_are_already_gone(tmp_path, monkeypatch):
    monkeypatch.setenv("IOS_WIFI_LOC_LOCKDOWN_DIR", "")
    store = StateStore(tmp_path / "state")
    data = store.load()
    data["discovery"] = [
        {
            "udid": UDID_A,
            "transport": "mobdev2",
            "connection": "wifi",
            "source": "pairing",
            "added_by": "pairing",
            "name": "iPhone17 PRO",
        }
    ]
    data["selected"] = {"udid": UDID_A, "transport": "mobdev2", "connection": "wifi", "name": "iPhone17 PRO"}
    store.save(data)
    payload = _console(store).payload()
    assert payload["devices"] == []
    assert payload.get("selected") in (None, {})
