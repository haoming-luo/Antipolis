<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/Antipolis.png" width="84" alt="Antipolis">
</p>

<h1 align="center">Antipolis 计划</h1>

<p align="center"><b>从一辆遥控小车出发，投身物理 AI。</b><br>
A journey into Physical AI, from a single toy car to teams of robots.</p>

<p align="center">
  <a href="docs/manual.md">操作手册</a> ·
  <a href="docs/experiments.md">动手实验</a> ·
  <a href="docs/engineering.md">开发指南</a> ·
  <a href="ROADMAP.md">计划与远景</a>
</p>

**Antipolis 计划，起源于 2025 年 12 月 25 日。**

第一次实验，我们把一辆几十块钱的遥控小车架了起来，四个轮子悬在空中。

电脑发出前进指令。约四分之一秒后，又发出停车指令。车轮向前转了一下，停了。

那一次，小车一厘米也没有走。我们的旅程却从这里开始了。

## 为什么叫 Antipolis

我喜欢法国南部。普罗旺斯–阿尔卑斯–蔚蓝海岸（PACA）是我最喜欢的地方之一。沿地中海从戛纳往尼斯走，途中有一座小城，叫昂蒂布（Antibes）。两千多年前，希腊人称它为 **Ἀντίπολις**。用拉丁字母写下来，就是 Antipolis。

1969 年，法国工程师 Pierre Laffitte 想在昂蒂布以北的丘陵间建一座科学与智慧之城。他希望大学、研究机构和企业能做邻居，让平日里难得碰面的人，有机会坐在一起。希腊语里意为「智慧」的 Sophia，和海边这座古城的名字连在了一起，成了今天的法国科技园 [Sophia Antipolis](https://www.sophia-antipolis.fr/histoire/)。

我喜欢这个名字，也喜欢它背后那个让不同领域的人做邻居的想法。

在法国工程师学校的求学经历，给了我挑战陌生问题的底气。后来做研究，我常常发现，在一门学科里苦思许久的问题，换到另一门学科里去看，忽然就有了思路。对我而言，这是学科交融最有意思的地方，也是许多创新的起点。

就这样，我们把这项计划命名为 Antipolis。

## 一个写成了圆圈的 W

我想在手机上画一条线，让小车照着走。有一次，我写下一个 W，屏幕上的小车却绕出了一个圈。

笔尖走到折角，随手一拐就能折返。车轮却有转弯半径。要写好这个字母，小车有时得先倒一段，再向前开。等到真的把车放在地上，电池还剩多少电、地面有多滑，又会改变它最后停下的位置。

这辆小车给我们出了第一道题：人随手画下的一笔，一台机器怎样才能在真实世界里把它走出来？

## 后来，又来了一辆车

<p align="center">
  <img src="docs/images/eight.png" width="29%" alt="手绘八字路线">
  <img src="docs/images/garage.png" width="29%" alt="车库与动作库">
  <img src="docs/images/duet.png" width="29%" alt="双车追浪预演">
</p>

我们给两辆车排了一段十五秒的节目，叫「追浪」。蓝车先驶入 S 弯，橙车晚 1.8 秒跟上。回程时，橙车领跑，蓝车跟随。

这 1.8 秒写在程序里。假如蓝车半路打了滑，橙车还是会准时出发。

要是前面只有一条窄路，橙车怎么知道什么时候才轮到自己？

## 我们与物理 AI

我希望有一天，能把一件事交给一群各有所长的机器人。它们知道自己能做什么，也看得见同伴的进度。路被堵住了，就一起换条路；一台机器停了下来，另一台能接过它未完成的工作。

**Antipolis 计划，是我们投身物理 AI（Physical AI）的起点。** 我们从机器人控制做起，走向多机器人协同。沿途的实验、走过的弯路，还有那些暂时没能回答的问题，都会留在这里。

眼下，我们想先让橙车学会等一等。等蓝车真正驶出那条窄路，再出发。

---

### 从「追浪」开始 · 0.8

下载仓库，直接用浏览器打开 [App/Resources/index.html](App/Resources/index.html)，保留同目录的 `studio.js`。无需安装依赖，无需小车。进入「车库 → 双车节目 → 追浪」，点「预演」，就能看到两辆车在回程时交换领跑。

在 iPhone 上，你可以画路线、手动遥控，也可以把一段驾驶动作录进车库，交给第二辆车镜像回放。首批实验用的是两辆 GP6WCAR。实车需要单独配置，请从[安装与操作手册](docs/manual.md)开始。

### 一起做实验

- [从 W 到双车接力](docs/experiments.md)：三组可以复做的实验，附记录表。
- [第一份实车笔记](Mac/GP6WCAR.md)：从控制帧到车轮第一次转动。
- [实现与验证](docs/engineering.md)：运动模型、时序、离线测试和接入新硬件的约定。
- [研究书架](docs/reading.md)：从车辆运动学到多机器人协同的延伸阅读。
- [Antipolis 计划路线图](ROADMAP.md)：从遥控车走向异构机器人。

如果你手边也有一台机器，欢迎带着一个具体的问题来。[告诉我们](https://github.com/haoming-luo/Antipolis/issues)它能做什么、你希望它做什么，以及第一次尝试时发生了什么。
