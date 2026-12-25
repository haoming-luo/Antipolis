# Antipolis 研究书架

[回到首页](../README.md) · [路线图](../ROADMAP.md)

按实验中遇到的问题选读。下面是原作者或机构维护的资料入口，并非当前项目的运行依赖。

### 画得出来，为什么开不出来？

- [Modern Robotics · 13.3.3](https://modernrobotics.northwestern.edu/nu-gm-book-resource/13-3-3-motion-planning-for-nonholonomic-mobile-robots/) — 从非完整运动约束理解汽车为什么不能横移。对照 W 实验，思考允许倒车会改变哪些可行路径。
- [Steven M. LaValle · Planning Algorithms](https://lavalle.pl/planning/) — 先读第 13 章的运动模型，再读第 14 章的微分约束下的规划。尝试指出当前规划器省去了哪些状态量。

### 指令写入成功，机器人就完成动作了吗？

- [Apple · Core Bluetooth](https://developer.apple.com/documentation/corebluetooth) — 配合 [Radio.swift](../App/Radio.swift)，顺着发现设备、连接和写入回调阅读。把每一项能证明的事实写在旁边。
- [ROS 2 · Actions](https://design.ros2.org/articles/actions.html) — 对照目标、反馈、结果和取消机制，思考“已请求停车”和“已确认静止”应当怎样分别表达。

### 如果走廊只有一条呢？

- [Open-RMF](https://www.open-rmf.org/) — 从共享空间与不同机器人车队的协调出发，重新审视两辆车共用一张时间表的局限。

### 关于这个名字

- [Lewis & Short · Antipolis](https://atlas.perseus.tufts.edu/dictionaries/entry/urn%3Acite2%3Ascaife-viewer%3Adictionary-entries.atlas_v1%3Alat.ls.perseus-eng2-n2890/) — 古希腊文 Ἀντίπολις、拉丁文 Antipolis 与今天的 Antibes。

- [Sophia Antipolis · Vision et histoire](https://www.sophia-antipolis.fr/histoire/) — 科技园的法文历史与命名故事。另有[英文版](https://www.sophia-antipolis.fr/en/history/)。
