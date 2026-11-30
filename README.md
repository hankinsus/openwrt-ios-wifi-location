# ios-wifi-loc 0.5.21

在 R4S 或其它 OpenWrt / Debian / Ubuntu 机器上，**一条命令**完成下载、补齐环境和安装。升级同一条命令即可，会保留已有口令和配对文件：

```sh
curl -fsSL https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/install.sh | sh
```

没有 `curl` 时：

```sh
wget -qO- https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/install.sh | sh
```

OpenWrt 常用：

```sh
uclient-fetch -O- https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/install.sh | sh
```

需要指定网卡，或先预览再安装：

```sh
curl -fsSL https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/install.sh | sh -s -- --interface br-lan
curl -fsSL https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/install.sh | sh -s -- --dry-run
```

在 OpenWrt 上如果存在 `br-lan`，并且你没有写 `--interface`，安装脚本会自动加上 `--interface br-lan`，方便在局域网打开页面。服务仍然不会监听 `0.0.0.0`。

卸载启动脚本和隔离环境（不卸载系统里的 Python，也不改防火墙；默认保留口令和配对文件）：

```sh
curl -fsSL https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/uninstall.sh | sh
```

同时删除状态目录：

```sh
curl -fsSL https://raw.githubusercontent.com/hankinsus/openwrt-ios-wifi-location/main/uninstall.sh | sh -s -- --purge-state
```

对外使用的公开仓库是 <https://github.com/hankinsus/openwrt-ios-wifi-location>。

已经把源码目录放到机器上时，也可以直接跑：

```bash
sh scripts/oneclick-install.sh --interface br-lan
sh scripts/oneclick-install.sh --interface br-lan --dry-run
sh scripts/oneclick-uninstall.sh
```

它会识别 OpenWrt（看 `/etc/openwrt_release`，用 `opkg`，OpenWrt 24.10+ 则用 `apk`）或 Debian/Ubuntu（`apt-get`），先打印要装的包、内存和磁盘，再补齐 Python 3.9+、pip 和 usbmuxd。优先创建 venv；OpenWrt 上没有 venv 模块时改把依赖装进隔离目录，不写入系统 site-packages。然后安装本工具和 `requirements-upstream.txt` 里的 pymobiledevice3，运行 preflight，并写入 procd 或 systemd。局域网访问用 `--interface br-lan`，只绑定这块网卡，不监听 `0.0.0.0`。

v0.3.0 按 NanoPi R4S（OpenWrt 24.10.0）与 iPhone 17 Pro（iOS 27.2.1）上的无线 `tunneld` + `--tunnel <UDID>` 定位流程做了相应调整：安装后会自动常驻 `pymobiledevice3 remote tunneld --protocol tcp --no-usb --no-usbmux --mobdev2`，网页改定位走 `--tunnel`。OpenWrt 的状态目录默认是 `/etc/ios-wifi-loc`（可写闪存）。`/var` 在 OpenWrt 上通常指向内存盘，所以不再把口令和配对文件放在 `/var/lib/ios-wifi-loc`。从旧版本升级时，会把已有口令、收藏和 `.plist` 迁移过来，不会轮换口令。

局域网页面**默认免密**。打开 `http://<路由器地址>:19443` 即可使用。这只适合受信局域网，请勿把 19443 端口暴露到公网。若需要口令，安装或启动时加 `--require-auth`，口令仍在状态目录的 `web.secret`，权限 `0600`。

支持同时管理多台 iPhone：每台设备有独立的模拟进程，给 B 设定位不会打断 A；清除某一台也只影响这一台。

v0.3.1 为每台正在模拟的设备加上自动重连守护：当手机休眠或 Wi-Fi 隧道复位导致 `simulate-location set` 因 `Network unreachable` / `DTX reader exiting` 退出时，会等待隧道恢复并按原坐标重新发起，直到你在页面上清除或改选其它坐标。网页顶部用设备下拉菜单选择已发现的 iPhone，配对卡片提供可复制的 Windows 三步说明。按钮点击会有按压和加载反馈；在普通 HTTP 局域网地址上，「当前位置」不再调用浏览器 GPS（会因非 HTTPS 被拒绝），请直接在地图点选或搜索地点。

v0.4.0 增加本机 iOS 快捷指令与地图分享接口（`/api/shortcut/set` 可解析高德 / 苹果 / 谷歌 / 百度分享链接或坐标，并自动把 GCJ-02、BD-09 转成 WGS-84），网页或快捷指令再次设置同一台设备时会自动替换旧坐标。配对页可下载 Windows 一键配对工具，并把 `C:\ProgramData\Apple\Lockdown\` 里的 `.plist` 直接上传到路由器；配对列表会显示设备名称。安装脚本自动识别 OpenWrt / Debian / Alpine，升级时保留状态。

v0.4.1 将网页默认端口改为 `19443`。Wi-Fi 断开再连上时，自动重连守护会发现 tunneld 换了新的隧道地址/端口，主动结束卡住的旧进程并按原坐标重新设置定位。设置过的坐标会写入状态文件，只有点「一键恢复真实定位」才会清除；路由器重启或服务拉起后，只要手机重新连上 Wi-Fi，就会自动按保存的坐标重新定位。网页默认地址改为 `http://<路由器地址>:19443`。

v0.4.2 整理了网页布局：地图仍在最上方，设备下拉框下只保留一张蓝边选中卡片，「高级 / 手动添加」只用于手工填写传输/标识/主机。复制按钮在普通 HTTP 局域网也能用；收藏下方可直接输入纬度、经度并跳转。

v0.4.3 把选中设备卡片改成横向紧凑布局（左侧名称与标识，右侧状态与「已选择」徽章），并把坐标输入合并进「搜索地点」：可以搜地名，也可以直接输入 `35.6812, 139.7671` 跳转，少一个模块。

v0.4.4 把两个已验证可用的 iOS 快捷指令做成网页一键安装按钮，并去掉下面繁琐的手动配置说明。安装后如路由器 IP 不是默认地址，在快捷指令里改成当前路由器地址即可：

- 地图分享定位：<https://www.icloud.com/shortcuts/cf3227b48a8f484283069a087727f861>
- 一键恢复真实定位：<https://www.icloud.com/shortcuts/395385a36be94384a85480d7459d1fa1>

配对列表的删除按钮与「我的收藏」统一为圆形浅底红 ×。网页「配对管理」默认只显示已导入列表和醒目的「下载 Windows 一键配对工具」按钮：双击运行即可自动检测/安装 Python（兼容 `python` / `py`，跳过 WindowsApps 空壳占位符；没有时用 `winget` 安装 Python 3.12 并刷新 PATH），开启开发者模式、配对并打开 Wi-Fi，再按当前网页地址把最新的 `<UDID>.plist` 和 `SystemConfiguration.plist` 自动上传到本机 `/api/pairing/import`。手动 PowerShell 步骤和拖拽上传收在默认折叠的「展开手动配置与手动上传」里，作为兜底。设备下拉框和选中卡片都会显示完整的手机名称与 iOS 版本（例如 `iPhone17 PRO (iOS 27.2.1)`），发现结果只有泛泛的「iPhone」时会回填已保存或配对记录里的名称，避免把友好名称冲掉。页面同时适配手机、iPad 和电脑宽度：窄屏竖排不溢出，长 UDID / IPv6 会换行，按钮更好点。

v0.4.5 修复了配对管理卡片下方漏出残缺 HTML 文本的问题。电脑端把主容器收窄到 720px 居中，地图与卡片对齐，手机和 iPad 仍自适应、不溢出。选中设备蓝框改为三行：第一行左侧是设备名与 iOS 版本（例如 `iPhone17 PRO · iOS 27.2.1`），右侧同一行是蓝色「已选择」徽章；第二行是 UDID 与隧道信息；第三行是绿色状态胶囊，单独占一行。折叠面板里的手动配置改回简短的几行命令；完整的自动检测/安装 Python、开启开发者模式、配对开 Wi-Fi、并按网页地址自动上传两个 `.plist` 的能力，仍然保留在 Windows 一键配对工具（`.bat`）里。同时去掉「当前模拟状态」卡片和页脚长说明，页脚只保留 `OpenWrt 无线虚拟定位 · v0.4.5`。

v0.5.21 让 Windows 一键配对工具也能完成 iOS 15 / 16 的首次设置。工具会读 iOS 版本：iOS 15 没有开发者模式，就跳过 `amfi`；iOS 16 及以上仍会询问是否开启。Wi-Fi 连接按该手机的 UDID 打开。iOS 17 以下在这台 Windows 电脑上用 USB 挂载开发者磁盘镜像（请保持解锁、屏幕亮着）；手机重启后镜像会卸掉，再运行一次即可。iOS 17 及以上仍是原来的配对、开发者模式和 Wi-Fi 流程，不挂这张镜像。

v0.5.20 修正 iOS 17 以下设备卡片的状态。这类手机用开发者模拟定位、不走隧道，定位已经成功时仍会显示「未连接」和「等待连接」。现在卡片右上角在有当前 IP 时显示「已发现」，没有 IP 时显示「未发现」；虚拟定位仍在生效时显示「已定位」，点「一键恢复真实定位」清掉之后不再留下「已定位」或「等待连接」。iOS 17 及以上的「未连接 / 已连接」「等待连接」「等待隧道」「隧道就绪」「模拟中」和自动重连文案保持不变。

v0.5.19 把快捷指令按钮上的「一键安装：」去掉，只保留「地图分享定位」和「恢复真实定位」；电脑端（宽度大于 1024px）把功能卡片从 720px 收窄到 600px 并略微收紧内边距，地图和页脚仍全宽，手机和 iPad 保持原来的自适应宽度。

v0.5.18 让东京、纽约等 8 个城市预设也和收藏、搜索、粘贴链接一样：点击只把地图移到该城市并提示再点「设置定位」，不再直接下发定位。

v0.5.17 让收藏、搜索地点和粘贴地图链接的反馈更明确：点击只把地图移到目标并提示再点「设置定位」，不会误触瞬间传送；收藏项会高亮，并平滑滚回地图，避免在手机上感觉点了没反应。城市预设按钮改为略小于主操作按钮的尺寸（桌面 13.5px / 36px 高，手机和 iPad 14px / 40px 高），既好看又容易点。同时为页面上的按钮、收藏行、下拉、图层、拖放区和折叠标题补齐悬停与按下动效。

v0.5.16 加大「选择目标位置」里东京、纽约等城市预设按钮：桌面约 15px 字号、最小高度 40px，手机和 iPad 上 16px、最小高度 44px，四列网格并加大间距，方便拇指点按，并带有清晰的悬停和选中状态。收藏列表在窄屏上同样加高触控区域。

v0.5.15 去掉网页里不再需要的传输类型展示：设备卡片只保留 UDID 和 IP 两行，不再显示「传输 mobdev2」；「高级 / 手动添加」也不再提供传输分段按钮，只填写标识和主机，提交时默认使用 Wi-Fi 虚拟定位所需的 `mobdev2`。后端接口仍接受显式 `transport`，兼容原有 API。

v0.4.14 改进手机和 iPad 上的网页操作：用自定义浅色下拉和分段按钮替换系统 `<select>`，避免 iOS / iPadOS Safari 弹出深色半透明浮层挡住设备卡片；设备卡片里 UDID 和 IP 各占一行，不再挤在同一行中途折断；打开或刷新页面只加载已保存的已知设备，不再自动发起实时扫描；探测按钮由「重新扫描」改为「添加设备检测」，点一下才发现并把新设备合并进持久列表，刷新后无需再扫也能立刻看到。

v0.4.13 修复 v0.4.12 一键配对 `.bat` 在中文 Windows 上仍解析失败的问题：提取器用 `IndexOf` 命中了头里 `$k='___PS1___'` 这一处，把命令行后半段当成脚本 `iex`。现在头改为 `powershell -EncodedCommand`（UTF-16LE base64，避免 cmd 拆引号），标记字符串在 stub 里拼接而成，并用 `LastIndexOf` 从最后一个分隔行之后截取脚本。

v0.4.12 修复中文 Windows 下一键配对 `.bat` 因 UTF-8 多字节字符加 `^` 续行被 cmd.exe 拆碎、根本没有跑到 PowerShell / `lockdown pair` 的问题：改成短 ASCII 头读取自身 UTF-8 内容，在 `___PS1___` 标记之后 `iex` 真正的脚本，并用 CRLF 与 UTF-8 BOM 下发；同时上传 Lockdown 目录里全部 `.plist`，方便再配对第二台手机。另外修复 v0.4.11 页脚把 `os_release_path=None` 当成跳过 `/etc/os-release`、R4S 上不显示 OpenWrt 的问题，并在缺少 os-release 时回退读取 `/etc/openwrt_release`；页脚改为相对整页水平居中。

v0.4.11 把网页标题和底部品牌从写死的「OpenWrt 无线虚拟定位」改成通用的「WiFi 虚拟定位」，并按 `/etc/os-release` 自动显示宿主机系统（如 `WiFi 虚拟定位 · OpenWrt · v0.4.11` 或 `WiFi 虚拟定位 · Ubuntu · v0.4.11`）；识别不到系统时只显示 `WiFi 虚拟定位 · v0.4.11`。文档和安装脚本里真正描述 OpenWrt 的说明保持不变。

v0.4.10 修复健康会话被 `restore_desired_loop` 每约 8 秒杀掉重建、界面反复闪「等待隧道恢复自动重连…」的问题。iOS 17+ 正常运行时一台设备有 2 个进程：`_hold` 看门狗和 `_simulate`（或 `simulate-location set`）子进程；`pids_matching(..., holders=True)` 会同时匹配这两类，长度为 2。v0.4.9 的 `resume_desired_targets` 用 `extras <= 1` 判断「已在保持」，健康的一对进程永远过不了，于是每轮恢复循环都 `set_location(replace=True)`。现在按 `_hold` 和模拟子进程分别计数：1 个看门狗且至多 1 个子进程视为 `already_holding`，只有重复 `_hold` / 重复子进程，或没有看门狗的孤儿模拟进程才会重拉。清理残留时仍会一次收齐全部三类进程。

v0.4.9 修复网页或快捷指令点「一键恢复真实定位」后，旧 `_hold` / `simulate-location` 被停掉、却立刻被 `restore_desired_loop` 再拉起一对新进程、手机仍停在虚拟定位的问题。根因是 `clear_location` 先停 holder、再（且仅在上游 `clear` 成功后）删除 `desired_targets`，期间又不持有与恢复循环共用的 `hold_spawn_lock`；慢的 `simulate-location clear` 会留下「已期望坐标、但未在保持」的窗口，恢复循环按原坐标 `set_location(replace=True)`。另外一旦把 `desired_targets` 直接 pop 掉，`backfill_desired_targets` 还能从会话里残留的经纬度把目标重建成 `enabled: True`。现在 `clear` 与恢复循环共用同一把可重入的 per-UDID 锁：先写入 `enabled: False` 的墓碑并清掉会话坐标，再停进程、跑上游 `clear`；即便上游失败也不再自动恢复。`resume_desired_targets` / `set_location(..., only_if_desired=True)` 在锁内再次确认目标仍启用，避免并发把 `_hold` 复活。正常「设置定位」写入的 `desired_targets` 以及升级后的自动恢复不受影响。

v0.4.8 修复实机上「1 秒真实定位、1 秒虚拟定位」来回跳的问题。排查确认这不是 watchdog / 网页 / 恢复循环在反复 `clear` 或重建进程（`simulate-location set` 进程一直活着，`reconnect_count` 仍为 0）：`pymobiledevice3` 11.63.1 的 `developer dvt simulate-location set` 只调用一次 `LocationSimulation.set()`，然后在同一条 DVT 会话里 `wait_return()` 干等。iOS 17+/27 的 CoreLocation 会把真 GPS / Wi-Fi 定位穿插进来。现在 `_hold` 在能导入上游 Python API 时，会在同一条持久 `LocationSimulation` 会话内按约 1 秒间隔重复 `set(lat, lon)` 压制回跳；测试用的假 `pymobiledevice3` 命令行路径保持不变。watchdog 对单次 tunneld 查询失败不再立即杀掉子进程。

v0.4.7 针对实机 `ps` / `logread` 里同时出现两个 `_hold`、两个 `simulate-location set`，以及旧 `tunneld` 占着 49151 导致 procd `ios-wifi-loc::tunneld` crash loop 的问题做了根治：按 UDID 加线程锁和 `fcntl.flock`，拉起新 `_hold` 前先按进程表和 `state.json` 清掉该设备的旧 `_hold` / `simulate-location`；`serve()` 启动和停止时统一接管，避免升级后孤儿进程继续占着连接。网页点「设置定位」即使坐标没变也会先停掉旧会话再重新下发。OpenWrt `start_service` / `stop_service`（以及 systemd / OpenRC）会清理残留 holder 和占用 49151 的旧 tunneld，并把 procd `respawn` 调整为 `3600 10 3`。页脚与上方卡片拉开间距并去掉多余白框；图层切换栏改为在地图两侧留白内换行，不再使用会在 Windows 下溢出的 `100vw`，六个按钮在手机 / iPad / 电脑都完整可见。

v0.4.6 把顶部地图恢复为视口全宽（电脑端约 420px 高，平板和手机自适应），功能卡片仍按 720px 居中。修复了删除状态卡片后 `paint()` 里残留的 `ready is not defined` 报错，并收紧页脚与空错误条的边距。选中设备卡片右上角徽章改为真实的隧道状态：「已连接」/「未连接」。服务启动或升级重启后，会在后台持续等待 tunneld 发现已保存的设备，再自动重新下发 `desired_targets` 里的坐标；运行中隧道短暂断开再连上时（即使地址端口没变），也会杀掉可能假活的 `simulate-location` 进程并重新设置，避免只显示「保持中、已重连」但手机定位已经掉了。安装/升级脚本仍保留 `/etc/ios-wifi-loc` 里的状态文件。仓库增加前端 JS 语法检查和手机 / iPad / 电脑三个视口的 Playwright 渲染回归，并由 GitHub Actions 在每次推送时自动运行。

iPhone 本机精简版在 `ios-native/`，许可证是 AGPL-3.0，和这个 Python 控制台不是同一个程序。本机程序用免费 Apple ID 侧载，描述文件大约 7 天有效；付费开发者计划不是前提。这个 Python 控制台不在 R4S 上安装该 App，因此没有该 App 的 7 天签名。手机开发者模式是系统开关，不是会员。

手机协议仍由上游 [pymobiledevice3](https://github.com/doronz88/pymobiledevice3) 执行。本工具不改路由、防火墙或 PassWall，不刷固件，也不使用 Apple ID。

## 安装时做了什么

`preflight` 报告架构、内存和初始化系统。内存很低或系统是 OpenWrt 时会警告，不会因此声称上游已经能跑。

OpenWrt 写入 procd 脚本，Debian/Ubuntu 写入 systemd 单元。两者都会拉起网页控制台和 `tunneld`，失败后有限次重试。进程重启不会重新发送坐标。编译用的 gcc、头文件和 libimobiledevice 只在 pymobiledevice3 不能直接装上时才补。启动时会把 `/etc/ios-wifi-loc/lockdown/*.plist` 同步到 `/var/lib/lockdown`，以便无线发现能用到配对记录。

默认只绑定指定网卡的地址，端口 `19443`。安装输出只打印口令文件路径，不打印口令内容。

128MB/MIPS 的 XE300 仍然不承诺能跑上游。

手动安装仍然可以，效果和上面那条命令相同：

```bash
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install .
python3 -m pip install -r requirements-upstream.txt
python3 -m ios_wifi_loc preflight
python3 -m ios_wifi_loc --state-dir /etc/ios-wifi-loc install --root / --interface br-lan
```

## 首次配对

用数据线把已解锁的 iPhone 接到电脑，在手机上点信任。网页「配对管理」里的 Windows 一键配对工具会安装 Python、完成配对、按 UDID 打开 Wi-Fi，并上传配对文件。iOS 15 没有开发者模式，工具会跳过；iOS 16 及以上会询问是否开启。iOS 17 以下还会在这台 Windows 电脑上通过 USB 挂载开发者磁盘镜像，请保持屏幕亮着。手机重启后镜像会卸掉，再运行一次工具即可。

也可以自己执行：

```sh
pymobiledevice3 lockdown pair
pymobiledevice3 lockdown wifi-connections on --udid <UDID>
# 仅 iOS 17 以下，并且走 USB，不要改成 Wi-Fi
pymobiledevice3 mounter auto-mount --udid <UDID> --version <主.次>
```

iOS 16 及以上如需开发者模式，再执行 `pymobiledevice3 amfi enable-developer-mode`。iOS 15 不要执行这一条。

配对文件通常在 Windows 的 `C:\ProgramData\Apple\Lockdown\` 或 macOS 的 `/var/db/lockdown/`。打开网页里的「配对管理」，把对应的 `<UDID>.plist` 和 `SystemConfiguration.plist` 拖进去即可，不用再通过 SCP 拷到路由器。多台手机就导入各自的 `<UDID>.plist`。

网页不会代跑配对命令，也不会绕过手机上的信任提示。完成后拔掉数据线。手机和这台主机留在同一个局域网。

## iOS 快捷指令

网页「iOS 快捷指令 & 地图分享」提供两个一键安装按钮，也可以直接打开下面的 iCloud 链接：

- 地图分享定位：<https://www.icloud.com/shortcuts/cf3227b48a8f484283069a087727f861>
- 一键恢复真实定位：<https://www.icloud.com/shortcuts/395385a36be94384a85480d7459d1fa1>

安装后如路由器 IP 不是默认地址，在快捷指令里改成当前路由器地址即可。接口仍是本机 `/api/shortcut/set` 和 `/api/shortcut/clear`，可解析高德 / 苹果 / 谷歌 / 百度分享链接或坐标。

## 日常使用

1. 浏览器打开 `http://<路由器局域网地址>:19443`。默认免密，进入后即可操作。
2. 页面会自动扫描局域网里的 iPhone。点「选择此设备」，或点「重新扫描」。
3. 在地图上点选位置、搜索地名、粘贴地图链接，或点城市预设。坐标按 WGS-84 发给手机；选用高德图层时会自动做 GCJ-02 转换。
4. 点「设置定位」或城市按钮，立即向当前选中的手机发送坐标。可再点另一台手机，给它设置不同的位置，不会打断第一台的模拟。
5. 选中设备卡片上的绿色状态条会显示保持与自动重连情况。请在苹果地图里看蓝点确认手机位置。第三方定位页在模拟打开时打不开或定不到位，先看下面的「预期差异」，不要先改 DNS 或分流。
6. 点「一键恢复真实定位」只会清除**当前选中**的那台手机。若上游没有成功，页面会写明不能确认已经恢复。
7. 收藏保存在路由器的状态目录里，重启后还在。

收藏、已选设备和各台手机的模拟会话记在状态目录的 `state.json`。口令文件和配对 plist 也在同一状态目录，但页面接口不会返回私钥或文件内容。

## 预期差异

模拟定位打开和关闭时，系统「地图」「天气」和第三方定位页的表现不一样。第三方页面失败时，先对照这一节，再决定要不要改 OpenWrt 网关、DNS 或分流。同一说明也在 [docs/预期差异.md](docs/预期差异.md)。

下面是一次已经做完的对照，不是推测。手机是 iPhone 17 Pro（只装了 eSIM），网关是隔离测试用的 NanoPi R4S/R6S。这次没有拿生产环境的反欺诈应用来测。

开发者模拟定位**关闭**：

- 真实 GNSS 正常。
- 第三方 App 里的定位页面能打开，也能定位。
- 所以这台网关的 DNS、分流和网络路径是通的。不要把后面「模拟打开」的失败先当成网络故障。

开发者模拟定位**打开**：

- 苹果「地图」和「天气」仍然显示设下去的坐标。
- 不少第三方定位页面会加载失败，或者一直定位不到。
- 系统「地图」和「天气」正常，只说明坐标已经进了系统定位，不能说明第三方页面会接受这次模拟。

结论：差别在系统开发者模拟结果本身，不在网络层。iOS 15 起，Core Location 会带上官方标记 `isSimulatedBySoftware`。模拟出来的 `CLLocation` 还经常缺字段或不正常。本工具只把纬度、经度交给 pymobiledevice3 的开发者 `simulate-location` / DVT `LocationSimulation.set`。精度、海拔、速度、方向由 iOS 自己填，常见是无效值，例如速度和方向为 `-1`。本工具不会去掉或藏起 `isSimulatedBySoftware`，也不会把这些字段改成看起来像真实 GNSS 的数。

iOS 17 及以上，服务会保住同一条 DVT 会话，并大约每秒用同一组坐标再 `set` 一次，用来减轻真实定位和虚拟定位来回跳。这仍然只是重复发送经纬度。iOS 17 以下不走这条保活，一次 `set` 会保持到 `clear`。

排查时按这个顺序：

1. 先只开关开发者模拟定位（网页上的「设置定位」和「一键恢复真实定位」）。DNS、分流、路由都先别动。
2. 清掉模拟之后，如果第三方定位页恢复正常，就不要从改 DNS 或分流规则开始查。
3. 苹果地图、天气能对上坐标，而第三方页面不行，按上面的预期差异处理。
4. 只有在模拟关闭、真实 GNSS 也不正常时，再去查网关、DNS 和分流。
