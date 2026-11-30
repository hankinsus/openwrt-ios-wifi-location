# 定位记录

这是一个只读的 iPhone 程序。它向系统申请「使用期间」定位，把 Core Location 回调原样显示并写入日志。它不设置、不覆盖、不清除系统定位，也不改 `isSimulatedBySoftware` 或 `isProducedByAccessory`。

它和 `ios-native/` 不是同一个程序，也不去改那个目录。路由器上的 Python 控制台仍然负责开发者模拟定位。本程序只在手机上看系统给出了什么。许可证与仓库根目录的 MIT 相同。

## 在 Mac 上构建

需要一台装有 Xcode 14 或更新版本的 Mac。部署目标是 iOS 15.0，以便装到 iOS 15.8.8，也能装到更新的系统。

占位 Bundle Identifier 是 `local.locationlogger.app`。工程没有填写 Development Team。模拟器构建不要求签名。装到自己的手机前：

1. 用 Xcode 打开 `ios-location-logger/LocationLogger.xcodeproj`。
2. 选中 LocationLogger 目标，打开 Signing & Capabilities。
3. 选择这台 Mac 上免费 Apple ID 的 Personal Team。
4. 把 Bundle Identifier 改成你自己的，避免和别的侧载程序冲突。

不要把 Apple ID、密码、证书、私钥或描述文件放进这个目录。免费描述文件大约 7 天过期，到期后用 Xcode 重新安装。本程序不会自己重新签名。

iPhone 6s Plus 上的 iOS 15 没有开发者模式开关。iOS 16 及以上另有系统里的开发者模式。本程序只读定位，不挂开发者磁盘镜像。

逻辑库可以单独测试，不需要手机：

```bash
cd ios-location-logger
swift test
```

`CLLocation` 的构造放在 `canImport(CoreLocation)` 里。Linux 上的 `swift test` 不编译那一组，也不生成 IPA。

## 界面在做什么

点「开始记录」才会申请使用期间的定位。授权状态显示为未决定、受限制、已拒绝、使用期间允许或始终允许。本程序只申请使用期间；如果系统显示始终允许，界面照实写，不会改系统授权。

精确或大致单独显示。大致位置时可以点「请求精确位置」，这是一次临时的精确授权，用途键是 Info.plist 里的 `MeasureFix`。仍然只读。已拒绝或受限制时不会再弹系统询问，界面说明到哪里改：iOS 15 在「隐私 → 定位服务」，较新的系统在「隐私与安全性 → 定位服务」。

每一条回调显示纬度、经度、水平精度、垂直精度、海拔、椭球高、速度、速度精度、方向、方向精度、定位时间、收到时间、距现在、楼层，以及 `isSimulatedBySoftware` 和 `isProducedByAccessory`。`sourceInformation` 缺失写成「未提供」，和「两个标记都是否」分开。

苹果把负的水平精度、垂直精度、速度、速度精度、方向、方向精度定义为无效。界面写成「无效」。海拔本身可以为负；垂直精度为负时，界面把海拔和椭球高也写成「无效」。这是本程序的显示约定，避免把无效的垂直解读成高度。原始数字在「本条原始值」、JSONL 和 CSV 里保持不变，包括常见的 `-1`。楼层 0 是地面，不是缺失。

第一条回调记成「初始」。之后 `isSimulatedBySoftware`、`isProducedByAccessory` 翻转，或 `sourceInformation` 从有到无、从无到有，各记一条带定位时间的变化。相同的来源不重复记。

「停止」只调用 `stopUpdatingLocation`，不再接收回调。它不清除开发者模拟定位。「清空」只删当前这一份日志。停止后再开始会新建一份，更早的文件还在文稿里。

日志在 App 的 Documents/`LocationLogger/`，同一会话有一份 JSON Lines 和一份 CSV。会话头包含机型（`UIDevice` 的 model）、`uname` 的 machine、系统名称和版本、Bundle Identifier 和应用版本。不写你在系统里起的设备名。导出走系统分享面板，分享的是当时文件的副本。导出的文件含有精确坐标，只发给你自己要看的地方。

记录只在前台进行。没有后台定位模式。退到后台后回调会停，这不是清除模拟定位。方案里的 `allowLocationSimulation` 是 `NO`。要用路由器控制台做开发者模拟时，不要再在 Xcode 的 Debug → Simulate Location 里选一个地点。

## 三种情况怎么记

下面是在你自己的手机上对照的步骤。写这份说明的环境没有把程序装到 iPhone 17 Pro 或 iPhone 6s Plus 上，所以这里不写实测读数。

你已经确认过：开发者模拟定位打开时，第三方定位页会拒绝，系统侧的原因是 iOS 设置了 `CLLocationSourceInformation.isSimulatedBySoftware`。本程序只把系统回调记下来，用来在你这次的日志里核对这一位，以及精度、海拔、速度、方向是有效数字还是负值。

1. 真实定位。先确认路由器网页上这台手机没有处于已定位。打开本程序，允许使用期间定位，点「开始记录」。看来源变化里的初始一行，以及软件模拟、外设产生和各项精度。
2. 开发者模拟打开。本程序保持在前台。在路由器网页给这台手机设置一个坐标。看来源变化里有没有一条带定位时间的新记录，以及原始值里的精度、速度、方向。
3. 恢复真实定位。在网页上点「一键恢复真实定位」，或用快捷指令「恢复真实定位」。继续看下一条变化。

清除之后，系统可能把 `sourceInformation` 拿掉，也可能留下对象并把标记改成否。两条都会被记下来。以你这次日志里的过渡为准，不要把本文当成已经测到的结论。

## 这次在 Linux 上验证了什么

2026-11-30，在 Linux x86_64、Swift 6.4.3 上执行 `swift test`。`LocationLoggerCoreTests` 21 项，失败 0。内容是格式、授权文案、来源变化，以及 JSONL/CSV 仍保留 `-1` 和 `isSimulatedBySoftware: true`。

没有执行 `xcodebuild`，没有签名，没有 IPA，没有在模拟器或真机上运行。`CLLocation` 适配的测试因本机不能 `import CoreLocation` 而没有编译。
