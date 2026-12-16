# Jetson Orin NX 系统搭建与环境配置全流程复盘

这台 Jetson 在记录开始时已经能进入 Ubuntu 桌面。本次实际操作从核对现有系统开始，随后接入实验室 Wi-Fi，通过 SSH 将连接从 2.4 GHz 切换到 5 GHz。

**最后一次实测**　带 `*` 的连接行显示 `5180 MHz`，信号值为 `52`。当时已启动 5 分钟回退定时器。是否取消回退、是否保存自动连接优先级、重启后是否仍优先连接 5 GHz，均待补充。

[硬件与准备](#hardware) · [镜像烧录](#image) · [首次启动与系统版本](#system) · [联网与 SSH](#access) · [5 GHz 切换](#switch) · [保存与复核](#persist) · [依赖与环境](#environment) · [复刻检查表](#checklist)

> **记录范围**　本文只使用本次对话中的终端截图、设备信息、操作反馈和此前整理的配置指南。正文按已知操作顺序记录。标有“待补充”的环节没有足够的实机记录。折叠区中的失败命令仅用于对照报错。

<a name="hardware"></a>
## 1. 硬件与准备工作

| 项目 | 本次记录 |
| --- | --- |
| 机载电脑 | NVIDIA Jetson Orin NX |
| 模组内存规格、载板型号及版本 | 待补充 |
| 系统存储介质、容量、供电规格 | 待补充 |
| 本机操作 | 显示器、Ubuntu 桌面终端 |
| 无线硬件 | 无线网卡和外置天线。网卡芯片型号、天线规格待补充 |
| 远程操作 | Windows 电脑，通过 SSH 连接 Jetson |
| 串口设备 | 系统中可见 `/dev/ttyTHS1`、`/dev/ttyTHS2`、`/dev/ttyTHS3`、`/dev/ttyTHS4`。载板引脚映射和实际使用的端口待补充 |

### 占位符与本次取值

复刻前先替换命令中的 `<…>`，去掉尖括号，保留命令中已有的引号。下表中的地址和名称只代表本次设备。密码、完整 MAC 地址、BSSID 和连接 UUID 不写入公开记录。

| 占位符 | 本次取值 | 用途 |
| --- | --- | --- |
| `<用户名>` | `qfrobot` | Jetson 登录用户 |
| `<主机名>` | `qfrobot-desktop` | 路由器和终端中显示的主机名 |
| `<IP地址>` | `192.168.3.130` | 当时路由器显示的 Jetson IPv4 地址 |
| `<无线网卡>` | `wlP1p1s0` | 注意首个 `P` 大写，后一个 `p` 小写 |
| `<测试热点名>` | `JetsonTest` | 早期连接测试 |
| `<SSID>` | `multiple_agents` | 2.4 GHz 与 5 GHz 共用的无线网络名称 |
| `<原连接名>` | `multiple_agents` | NetworkManager 原连接配置 |
| `<5GHz连接名>` | `multiple_agents-5G` | 本机建立的 5 GHz 专用配置，仍使用原 SSID |
| `<接入点BSSID>` | 按实际接入点替换 | 仅用于比对扫描结果 |

<a name="image"></a>
## 2. 系统镜像烧录

本次接手的是已有系统的设备。对话中没有烧录过程或烧录日志，无法从运行中的系统版本确定当时使用的镜像文件。

| 复刻所需信息 | 记录 |
| --- | --- |
| 镜像来源、文件名、镜像版本、校验值 | 待补充 |
| 烧录主机、烧录工具及版本 | 待补充 |
| 目标存储设备、烧录方式、参数与命令 | 待补充 |
| 烧录完成提示及启动验证 | 待补充 |

<a name="system"></a>
## 3. 首次启动与基础设置

首次启动向导、账号创建、语言、时区及其他初始化设置均待补充。已有记录可以确认桌面和终端可用，终端身份为 `<用户名>@<主机名>`。

| 系统项 | 已记录的值 |
| --- | --- |
| 操作系统 | Ubuntu 22.04.5 LTS |
| 架构 | `arm64` |
| Linux 内核 | `5.15.148-tegra` |
| NVIDIA Jetson Linux / L4T | `R36.4.3` |
| JetPack | 此前指南记录的对应版本为 `6.2`。完整 SDK 的安装情况待补充 |

`R36.4.3` 是已记录的 L4T 版本。系统版本查询命令和原始镜像版本待补充。

<a name="access"></a>
## 4. 接入 Wi-Fi 与 SSH

### 4.1 本机联网

最初因未安装天线而搜不到实验室 Wi-Fi，装好天线后已成功连接。

<details>
<summary>本机终端留存的热点测试和扫描命令（两组截图的相对先后待补充）</summary>

手机热点测试已返回 `successfully activated`。截图中的测试热点频率为 `5745 MHz`。

```bash
nmcli --ask device wifi connect '<测试热点名>'
nmcli -f SSID,BSSID,FREQ,SIGNAL device wifi list --rescan no
```

实验室网络的定向扫描及结果筛选也有终端记录。

```bash
sudo nmcli device wifi rescan ssid '<SSID>'
sleep 5
nmcli -f SSID,BSSID,FREQ,SIGNAL device wifi list --rescan no
nmcli -f SSID,BSSID,FREQ,SIGNAL device wifi list --rescan no | grep -Ei '<SSID>|<接入点BSSID>'
```

首次接入实验室网络所用的具体命令或桌面操作待补充。

</details>

### 4.2 远程访问与频段核对

路由器显示 `<主机名>` 在线，地址为 `<IP地址>`。后续操作使用 Jetson 的 SSH 终端。SSH 登录目标写作 `<用户名>@<IP地址>`。实际登录命令、SSH 服务安装和首次启用过程待补充。

在 SSH 终端查看网卡、活动连接和两个频段的信号。

```bash
nmcli -f DEVICE,TYPE,CONNECTION dev status
nmcli -f IN-USE,SSID,FREQ,SIGNAL dev wifi list --rescan yes | grep -E '<SSID>|^\*'
```

| 连接状态 | SSID | 频率 | 频段 | SIGNAL |
| --- | --- | --- | --- | ---: |
| 扫描可见 | `multiple_agents` | 5180 MHz | 5 GHz | 54 |
| `*` 当前连接 | `multiple_agents` | 2462 MHz | 2.4 GHz | 53 |

无线设备行显示 `wlP1p1s0  wifi  multiple_agents`。两行 SSID 相同，判断当前频段看带 `*` 的行。Windows 端此前记录的 5180 MHz、信道 36、WPA2 个人版 / CCMP 仅作对照。

### 4.3 尝试调整原配置的自动连接优先级

先查询活动配置名，输出为 `multiple_agents`。

```bash
nmcli -g GENERAL.CONNECTION device show '<无线网卡>'
```

<details>
<summary>首次修改失败的命令与输出，仅作复盘</summary>

```bash
LAB_UUID=$(nmcli -g GENERAL.CON-UUID device show '<无线网卡>')
[ -n "$LAB_UUID" ] && nmcli connection modify uuid "$LAB_UUID" connection.autoconnect yes connection.autoconnect-priority 50
```

```text
Error: Failed to modify connection 'multiple_agents': Insufficient privileges
```

</details>

本次没有写入优先级 `50`。后续修改系统连接时使用 `sudo`。自动连接优先级用于选择连接配置，频段限制另由 `wifi.band` 控制。

<a name="switch"></a>
## 5. 通过 SSH 切换到 5 GHz

### 5.1 保留原配置，创建副本

先检查副本是否存在，找不到时才克隆。本次终端已返回 `cloned as multiple_agents-5G`。下方将当时连在一起执行的克隆和修改分开列出，便于区分哪一步成功。

```bash
sudo -v &&
( sudo nmcli -g connection.uuid con show id '<5GHz连接名>' >/dev/null 2>&1 || sudo nmcli con clone '<原连接名>' '<5GHz连接名>' )
```

<details>
<summary>首次写入信道失败，仅作复盘。复刻时直接进入 5.2</summary>

```bash
sudo nmcli con modify '<5GHz连接名>' wifi.band a wifi.channel 0 wifi.bssid '' connection.autoconnect no
```

```text
Error: failed to modify 802-11-wireless.channel: '0' is not a valid channel.
```

当时执行的检查命令如下。

```bash
sudo nmcli -f connection.id,connection.autoconnect,802-11-wireless.band con show '<5GHz连接名>'
```

副本存在，`connection.autoconnect` 仍为 `yes`，`802-11-wireless.band` 仍为 `--`。因此保留副本，直接修正属性。

</details>

### 5.2 修正信道写法，验证副本

本机直接写入数字 `0` 会报错。改用两个英文单引号 `''` 清除信道限制，读取时显示 `0`。保留自动选信道，清除 BSSID 限制，频段限定为 5 GHz。

```bash
sudo nmcli con modify '<5GHz连接名>' connection.autoconnect no wifi.channel '' wifi.bssid '' wifi.band a &&
sudo nmcli -f connection.id,connection.autoconnect,802-11-wireless.band,802-11-wireless.channel con show '<5GHz连接名>'
```

截图中的回读结果如下。

```text
connection.id:                  multiple_agents-5G
connection.autoconnect:         no
802-11-wireless.band:           a
802-11-wireless.channel:        0
```

此时已确认副本参数。`autoconnect no` 是试连前的设置，实际连接频率在第 5.4 节核对。

### 5.3 启动回退定时器并试连

> **复刻前先读第 6 节。** SSH 在切网时可能断开。两条命令通过 `&&` 串联，先在 Jetson 上安排 5 分钟后尝试恢复原配置，再启动 5 GHz 连接。原配置仍保留。计时期间保持设备通电。

```bash
sudo systemd-run --unit=wifi-back --on-active=5min --timer-property=AccuracySec=1s /usr/bin/nmcli con up id '<原连接名>' ifname '<无线网卡>' &&
sudo systemd-run --collect /usr/bin/nmcli -w 45 con up id '<5GHz连接名>' ifname '<无线网卡>'
```

终端显示 `wifi-back.timer` 已启动，计划调用 `wifi-back.service`，试连任务也已启动。`5min` 是回退等待时间，`AccuracySec=1s` 是定时精度设置，`-w 45` 是本次连接命令的等待秒数。

### 5.4 验证实际频率

```bash
nmcli -f IN-USE,SSID,FREQ,SIGNAL dev wifi list --rescan no | grep '^\*'
```

最后一张终端截图中的有效行如下。

```text
*  multiple_agents    5180 MHz    52
```

**验证通过**　同一 SSID 的活动频率已由 2462 MHz 切换到 5180 MHz（5 GHz，信道 36）。此次回显能证明当时的连接频段。切换后是否重新建立了独立 SSH 会话、当时的活动配置名以及 5 分钟后的连接状态，均待补充。

<a name="persist"></a>
## 6. 取消回退与保存优先级（执行结果待补充）

实际操作记录止于第 5.4 节。对话随后给出了以下收尾方案，未收到执行结果。

| 待核对项 | 对话中的目标值 | 实测结果 |
| --- | --- | --- |
| 5 GHz 配置 | `connection.autoconnect yes`，`connection.autoconnect-priority 100` | 待补充 |
| 原双频配置 | `connection.autoconnect yes`，`connection.autoconnect-priority 50` | 待补充 |
| 回退定时器 | `wifi-back.timer` 已停止，状态为 `inactive` | 待补充 |
| 重启后的自动连接 | 5 GHz 可用时优先选择 5 GHz 配置 | 待补充 |

<details>
<summary>对话中给出的收尾命令。仅适用于复刻当次的 5 分钟试连窗口，执行情况待补充</summary>

当时约定先确认新 SSH 会话可用、当前连接为 5 GHz 副本、实际频率为 5 GHz，再取消回退并保存优先级。已过试连窗口时，先核对实际状态。下列代码中的 SSID 按本次名称用于正则匹配。

```bash
sudo -v &&
[ "$(nmcli -g GENERAL.CONNECTION dev show '<无线网卡>')" = '<5GHz连接名>' ] &&
nmcli -c no -t -f IN-USE,SSID,FREQ dev wifi list ifname '<无线网卡>' --rescan no | grep -E '^\*:<SSID>:5[0-9]{3}' &&
sudo systemctl is-active --quiet wifi-back.timer &&
sudo systemctl stop wifi-back.timer &&
sudo nmcli con modify '<5GHz连接名>' connection.autoconnect yes connection.autoconnect-priority 100 &&
sudo nmcli con modify '<原连接名>' connection.autoconnect yes connection.autoconnect-priority 50 &&
echo 'OK: 5 GHz preferred'
```

对话中给出的只读复核命令如下。定时器状态、活动配置、实际频率、保存的优先级需要分别检查。

```bash
nmcli -g GENERAL.CONNECTION dev show '<无线网卡>'
nmcli -c no -f IN-USE,SSID,FREQ,SIGNAL dev wifi list ifname '<无线网卡>' --rescan no | grep '^\*'
systemctl is-active wifi-back.timer
nmcli -f NAME,AUTOCONNECT,AUTOCONNECT-PRIORITY con show | grep -F '<SSID>'
```

</details>

<a name="environment"></a>
## 7. 依赖、工具安装与环境参数（待补充）

已在终端使用 `nmcli`、`sudo`、`systemd-run`、`grep` 和 `sleep`。相关软件包的安装来源、版本号和安装命令待补充。已执行的网络操作使用 NetworkManager 连接配置和 systemd 临时任务，未提供手工编辑的网络配置文件路径。

此前的配置指南还涉及 ROS 2 和 PX4。下表保留当时提到的包名、路径和参数，供后续核对。对话中没有相应的安装、构建、配置写入或通信验收输出。

| 环节 | 此前指南中提到的项目 | 本机记录 |
| --- | --- | --- |
| SSH | `openssh-server`、`/etc/ssh/ssh_host_ed25519_key.pub` | 已使用 SSH。软件版本和密钥核对情况待补充 |
| 系统依赖与软件源 | `curl`、`ca-certificates`、`software-properties-common`、`git`、`build-essential`、`cmake`、`/etc/apt/sources.list`、`/etc/apt/sources.list.d/` | 安装过程、实际源配置和版本待补充 |
| ROS 2 | Humble、`ros-humble-ros-base`、`python3-colcon-common-extensions`、`python3-rosdep`、`python3-vcstool` | 安装命令的执行记录和验证结果待补充 |
| ROS 环境与依赖索引 | `/opt/ros/humble/setup.bash`、`/etc/ros/rosdep/sources.list.d/20-default.list`、`ROS_DISTRO` | 文件是否存在及变量实测值待补充 |
| 工作空间与构建 | `~/ros2_px4_ws/src`、`~/ros2_px4_ws/install/setup.bash`、`px4_msgs`、`Micro-XRCE-DDS-Agent` | 实际工作空间、消息分支、Agent 版本及构建结果待补充 |
| 飞控与串口 | `UXRCE_DDS_CFG`、`SER_TEL2_BAUD`、`uxrce_dds_client` | 飞控型号、PX4 固件版本、接线、串口、波特率及通信验证待补充 |
| Agent 自启动 | `/etc/systemd/system/jetson-px4-agent.service`，涉及 `User`、`WorkingDirectory`、`ExecStartPre`、`ExecStart`、`SupplementaryGroups` | 服务文件内容、是否启用、冷启动验证待补充 |

此前指南引用的 Pixhawk 6C、PX4 `1.17.0`、`px4_msgs release/1.17`、Agent `v2.4.2` 和 `115200` 波特率均为原教程示例。本机对应值待补充。

<a name="checklist"></a>
## 8. 复刻检查表

- [ ] 补齐镜像文件、烧录参数与首次启动记录。
- [x] 确认本次设备的 Ubuntu、架构、内核和 L4T 版本。
- [x] 确认实验室 Wi-Fi 可连接，能够通过 SSH 操作 Jetson。
- [x] 确认原连接位于 2462 MHz，同名网络也提供 5180 MHz。
- [x] 克隆配置并回读 `band a`、`channel 0`、`autoconnect no`。
- [x] 启动 5 分钟回退任务，试连后确认活动频率为 5180 MHz。
- [ ] 补齐回退定时器、两份配置优先级及重启后的实际连接结果。
- [ ] 补齐依赖安装、ROS 2 环境、PX4 通信和自启动的实机记录。
