from __future__ import annotations

from ios_wifi_loc import __version__
from ios_wifi_loc.guide import pair_guide
from ios_wifi_loc.web_page import render_page
from ios_wifi_loc.windows_pair import PS_MARKER, extract_embedded_ps_body, render_windows_pair_bat


def test_version_is_0521():
    assert __version__ == "0.5.21"
    html = render_page("csrf", no_auth=True, platform="")
    assert "<title>WiFi 虚拟定位</title>" in html
    assert "WiFi 虚拟定位 · v0.5.21" in html
    assert "v0.5.20" not in html


def test_windows_bat_supports_pre17_setup_without_changing_ios17():
    script = render_windows_pair_bat("http://10.16.1.2:19443")
    body = extract_embedded_ps_body(script)
    header = script.rsplit("\r\n" + PS_MARKER + "\r\n", 1)[0]
    header.encode("ascii")
    assert "--mobdev2" not in body
    assert "-m pymobiledevice3 lockdown pair" in body
    assert "-m pymobiledevice3 lockdown info" in body
    assert "-m pymobiledevice3 lockdown wifi-connections on --udid $udid" in body
    assert "-m pymobiledevice3 amfi enable-developer-mode --udid $udid" in body
    assert "-m pymobiledevice3 mounter auto-mount --udid $udid --version $versionHint" in body
    assert "-m pymobiledevice3 mounter auto-mount --udid $udid\n" in body.replace("\r\n", "\n")
    assert "$knownVersion = $null -ne $iosMajor" in body
    assert "$pre17 = $knownVersion -and ($iosMajor -lt 17)" in body
    assert "$noDevMode = $knownVersion -and ($iosMajor -lt 16)" in body
    assert "这台是 iOS 15 或更早，没有开发者模式，已跳过。" in body
    assert "没有读到 iOS 版本。将仍尝试开发者模式，且不自动挂载磁盘镜像。" in body
    assert "现在开启开发者模式？(Y/n)" in body
    assert "Press Enter when the iPhone screen is on" in body
    pair_at = body.index("-m pymobiledevice3 lockdown pair")
    info_at = body.index("-m pymobiledevice3 lockdown info")
    wifi_at = body.index("wifi-connections on --udid $udid")
    skip_at = body.index("没有开发者模式，已跳过")
    amfi_at = body.index("amfi enable-developer-mode --udid $udid")
    mount_at = body.index("mounter auto-mount --udid $udid --version $versionHint")
    upload_at = body.index("/api/pairing/import")
    assert pair_at < info_at < wifi_at < skip_at < amfi_at < mount_at < upload_at
    assert body.index("if ($pre17)") < mount_at
    assert body.index("if ($noDevMode)") < skip_at
    # A failed mount still uploads the pairing files, then exits unsuccessfully.
    assert body.index("配对文件已上传，但开发者磁盘镜像没有挂上") < body.index("配对完成。")
    assert "SystemConfiguration.plist" in body
    assert "Get-ChildItem -LiteralPath $dir -Filter '*.plist' -File" in body


def test_pairing_page_and_guide_describe_pre17_setup():
    html = render_page("csrf", no_auth=True)
    assert "iOS 15 没有开发者模式，会跳过" in html
    assert "USB 挂载开发者磁盘镜像" in html
    assert "不要加 --mobdev2" in html
    assert "iOS 15 没有这一项，不要执行下面的 amfi" in html
    assert "pymobiledevice3 lockdown wifi-connections on --udid <UDID>" in html
    assert "pymobiledevice3 mounter auto-mount --udid <UDID> --version <主.次>" in html
    assert "pymobiledevice3 amfi enable-developer-mode" in html
    guide = pair_guide()
    assert "不执行配对" in guide
    assert "iOS 15 没有这一项，不要执行 amfi enable-developer-mode" in guide
    assert "pymobiledevice3 lockdown wifi-connections on --udid <UDID>" in guide
    assert "pymobiledevice3 mounter auto-mount --udid <UDID> --version <主.次>" in guide
    assert "不要加 --mobdev2" in guide
