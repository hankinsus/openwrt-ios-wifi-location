# 轨迹仿真示例

这段代码给自己的 App 或测试目标用。它实现 `docs/轨迹仿真设计.md` 里的合成定位和日志回放。设计说明以那份文档为准。

合成的 `CLLocation` 只在本进程里交给你的代码。这里没有 `CLLocationManager`，不写入系统定位服务，不走开发者 `simulate-location` / DVT，不经过路由器，也不提供给其它 App。它不能、也不打算让模拟定位通过第三方页面的检测。

拷贝方式：把 `Sources/TrajectorySample` 放进你的 App 或测试目标，或把这个目录加成本地 Swift 包。不要把它编进 `ios-location-logger`。那个程序只负责观察系统回调。

调试开关只应出现在 Debug 或测试里，例如：

```swift
let provider = try makeSampleProvider(.synthetic(.urbanStopAndGo, seed: 7, markSimulated: true))
provider.start()
let fix = provider.nextFix()
```

`nextFix()` 在 `start()` 之前返回空。XCTest 直接取下一帧，不需要跑主循环，也不需要手机。

回放使用定位记录程序写出的 JSONL。`type` 为 `fix` 的行会按原样读入；文件头、来源变化和错误行会被跳过。`markSimulatedOverride` 只改本进程里的 `AppFix.markedSimulated`，以及由此构造的 `CLLocation` 上的 `softwareSimulationState`。日志里的 `source` 保持原样。

在能 `import CoreLocation` 的系统上，`makeSampleCLLocation` 用 `CLLocationSourceInformation(softwareSimulationState:andExternalAccessoryState:)` 构造对象。Linux 上这个文件不编译。

## 这次在 Linux 上验证了什么

2026-11-30，Swift 6.4.3，`swift test`：`TrajectorySampleTests` 19 项，失败 0。覆盖大圆和局部 ENU、梯形速度、转弯速率、同一颗种子可重复、室内和蜂窝场景的 `-1`、丢点、跳跃、GPX 和 JSONL 回放。

没有在 Xcode 里编译这个包，没有真机，也没有把样本送进系统定位。
