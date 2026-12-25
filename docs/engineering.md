# 开发与验证

[回到首页](../README.md) · [实车笔记](../Mac/GP6WCAR.md) · [动手实验](experiments.md)

## 从一条线读源码

1. [index.html](../App/Resources/index.html) 处理触控、路径简化和预览。从 `makePlan` 进入规划器。先看前进与倒车候选，再看误差和时间约束。它是针对当前底盘的启发式搜索，并不保证找到最优解。
2. [studio.js](../App/Resources/studio.js) 管理车库、动作录制、标定和回放。每个车位单独存储数据。手动录下的是输入时序，不是车身位置。
3. [Antipolis.swift](../App/Antipolis.swift) 在 iOS 的 WKWebView 中加载本地资源并接入消息桥。浏览器没有这座桥，只能预演。
4. [Radio.swift](../App/Radio.swift) 在主队列管理蓝牙连接、会话、超时和停车。切车时先请求中立并等待写入确认。切换成功后换发会话标识，避免上一辆车的控制消息继续生效。
5. [CarCommand.swift](../App/CarCommand.swift) 包含车位筛选、编码、标定和时序规则。先看 `MotionGate`，再读 `Shuttle` 与 `Duet`。不要绕开控制门直接从界面写蓝牙。

### 区分三种时间

- **行驶时间**：标定取驱动与中立指令的时间差。用停车后测得的距离除以时间，得到这次试验的等效速度。左右各用三圈均值；内部保留每四分之一圈的秒数。
- **编排时间**：路线与车库回放使用 20 ms 的时间单位，三个双车节目按 100 ms 编码。它们表示计划，不等于无线传输频率。预演和原生执行都有节目表，修改时请同时更新并运行测试。
- **观测时间**：相机、里程计或其他传感器看到车身到达目标的时刻。当前没有这一项，不能用蓝牙回执代替。

## 离线测试

从仓库根目录运行。下面的测试不连接小车。建议使用 Node.js 22、Python 3 和 macOS 的 Swift 工具链。

```sh
node test-routes.cjs
python3 Mac/test_car_trace.py
mkdir -p build
swiftc App/CarCommand.swift Mac/CheckCommands.swift -o build/checks
./build/checks
```

路线测试覆盖 60 组直线支路、36 组 W 类折返、12 组标定运动学和 12 个代表性图形。部分图形故意超出误差门限，输出「拒绝」是正确结果。Swift 测试验证帧编码、车位匹配、停车互锁、计时及双车节目。Python 测试使用合成数据，不需要手机日志。

界面测试需要本机已安装 Google Chrome 和 Node 版 Playwright。首次安装依赖需要网络，测试用模拟消息桥，页面离线运行，截图写入被忽略的 `screenshots/`。

```sh
npm install --no-save --package-lock=false playwright@1.62.1
node test.cjs
node test-studio.cjs
```

在安装了完整 Xcode 的 Mac 上，可无签名验证 iOS 工程：

```sh
xcodebuild -project Antipolis.xcodeproj -scheme Antipolis -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO build
```

## 接入不同的机器人

当前的两个车位共用同一种指令格式。只更改广播名无法让另一种硬件兼容。接入新平台时，建议先提交一份设备说明和离线测试：

| 先回答的问题 | 最小证据 |
| --- | --- |
| 它能做哪些动作？ | 正向、反向、能否原地转向、速度和角度单位 |
| 它怎样停止？ | 停止请求、确认含义、失联行为、人工断电方式 |
| 它知道自己在哪吗？ | 观测来源、坐标系、时间戳与过期处理；没有则明确写无 |
| 两台机器能否共享任务？ | 能力差异、谁有通行权、等待和取消条件 |

先让模拟驱动通过重复指令、乱序、延迟、断联与重新连接测试，再单独验证硬件。新设备不应继承另一台机器的停车假设。避免把样车的换档、转弯和断联结论写成通用协议。

## 数据边界

本仓库只保留独立编写的代码、模拟截图和整理过的实验记录。[本地解析器](../Mac/car_trace.py)只应用于自己获准记录的玩具车会话。请勿提交原始蓝牙日志、真实设备标识、私人签名或本地配置。提交前检查 `git diff --cached`，尤其注意 Xcode 自动改写的开发团队设置。
