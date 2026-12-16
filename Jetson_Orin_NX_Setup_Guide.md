# Jetson Orin NX 系统搭建与环境配置全流程

> 本文根据 2026-12-15 ~ 2026-12-16 的实际操作记录整理，用于日后在 NVIDIA Jetson Orin NX 上复刻 PX4 / ROS 2 offboard 上位机开发环境，并为后续接入 Mid-360 激光雷达、深度相机、实现自主飞行探索与自主投放提供基础环境。

## 关于本文档

**变更背景**

- 记录对象是"已有 Ubuntu 系统、可 SSH 登录"的 Jetson Orin NX 板，从安装 ROS 2 依赖开始，到 `px4_msgs` 与 uXRCE-DDS Agent 编译验证通过为止。
- 2026-12-16 追加了一次 **Release 构建**（`-DCMAKE_BUILD_TYPE=Release`），把工作区统一成优化构建，供后续感知 / 规划 / 控制节点复用；相关命令、取舍与验证方式见 §7.2、§7.5、§8。
- 整理成文的目的：把踩过的坑（apt 锁冲突、断连、包名错误、rosdep 超时等）固化为可复刻步骤，便于公开仓库查阅。

**主要内容**

- 版本信息、硬件前提、远程访问约定
- 依赖安装、软件源替换、Git 加速
- `.bashrc` 环境加载、飞控串口参数
- 源码拉取、colcon 编译（含 Release）、Agent 启动与验证
- 编译优化的作用范围与"重编译 ≠ 重装系统"说明
- 常见问题（11 类）、待补充清单、后续规划

**使用 / 查看方式**

- 可直接作为 GitHub 仓库文档阅读；按 §0 → §10 顺序执行即可复刻。
- 代码块中 `<...>` 包裹的字段必须按实际环境替换（IP、用户名、串口路径、包名等）。
- 只想快速复刻：看 §5（依赖安装）、§7（命令速查）、§8（验证结果）。
- 想理解设计取舍：看 §7.5（编译优化）、§9（问题排查）。

**注意事项**

- 硬件相关步骤（载板型号、引脚、接线）必须查厂家资料，**不要照抄其他板子的设备名**。
- 标注 ✅ 的是本次已验证；标注 ⚠️ 的是未执行或未确认，复刻时需自行补齐。
- 不要对 JetPack 系统执行 `apt upgrade`（见 §3、§9.11）。

**标注约定**

- ✅ 本次对话中已实际执行并确认
- ⚠️ 待补充：本次未涉及或未确认，需按实际情况补齐
- 所有 `<...>` 包裹的字段都需要按你的实际环境替换

---

## 0. 环境总览与版本信息

| 项目 | 实际值 | 来源 / 备注 |
|------|--------|-------------|
| 目标板 | NVIDIA Jetson Orin NX | 用户说明；apt 源含 `jetson/t234`，属 Orin 系列 |
| 系统 | Ubuntu 22.04 (jammy) arm64 | apt 源路径 `ubuntu-ports ... jammy` |
| L4T / JetPack | r36.4（JetPack 6 系列） | `repo.download.nvidia.com/jetson/common r36.4`、`t234 r36.4` |
| 主机名 | `qfrobot-desktop` | 终端提示符 |
| 用户名 | `qfrobot`（需 sudo 权限） | 终端提示符 `[sudo] password for qfrobot` |
| 板端 IP | `192.168.3.130` | SSH 连接目标 |
| 上位机 IP | `192.168.3.122` | `Last login ... from 192.168.3.122` |
| 时区 / 时间 | Asia/Shanghai (CST, +0800)，NTP 已同步 | `timedatectl` 超时后用备用方法读到 |
| ROS 2 | Humble | `echo $ROS_DISTRO` → `humble` |
| PX4 固件 | 1.17.0（机架 Quadrotor x / Generic Quadcopter） | QGC 截图确认 |
| px4_msgs | `release/1.17` | 按固件版本选定 |
| Micro-XRCE-DDS-Agent | v2.4.2 | 源码编译 |
| 工作区 | `~/ros2_px4_ws` | 本次新建 |
| 工作区构建类型 | Release（`-DCMAKE_BUILD_TYPE=Release`） | 2026-12-16 重编译确认，供后续节点复用 |
| 串口目标波特率 | 921600 | 历史项目经验 + 教程要求（飞控侧尚未复核） |
| 后续目标硬件 | Mid-360 激光雷达 + 深度相机 | 用户规划，尚未采购 / 安装（见 §11） |

> 说明：此前 Radxa 板项目记录中的 `px4_msgs 1.15`、`/dev/ttyS4` 属于另一套硬件，**不适用于本板**。

---

## 1. 硬件与准备工作

✅ 已确认的部分：

- 通过 SSH 从 Windows 终端（WindTerm）远程操作板子，共用到多个标签页（`192.168.3.130`、`192.168.3.54`）。
- 板子已装好 Ubuntu 并可远程登录，本次工作从"已有系统"开始。
- 飞控用 USB 连接 QGC 查看固件版本；串口连接尚未建立。

⚠️ 待补充：

- 载板的**准确型号、版本和厂家引脚图**。
- 串口对应的 Linux 设备节点、电平兼容、引脚复用、TX/RX/GND 定义。
- 飞控 TELEM2 与 Jetson 之间的实际接线（TX↔RX 交叉、共地、3.3V 电平）。
- 接线前必须切断两端所有供电（包括 USB）；**不要把飞控 TELEM 的电源针接入 Jetson**。

---

## 2. 系统镜像烧录

⚠️ **待补充**（本次对话完全没有涉及镜像下载、烧录、初次开机引导等步骤）。

如需补齐，建议记录：JetPack SDK Manager 版本、目标板型号、烧录介质（NVMe / eMMC / SD）、L4T 版本 r36.4 的具体来源。

---

## 3. 首次启动与基础设置

✅ 从终端输出可确认的状态：

- 系统时钟：`System clock synchronized: yes`、`NTP service: active`，时区 `Asia/Shanghai`。
- `timedatectl` 曾超时（`Timed out waiting for a response from timedatectl. Trying alternative methods...`），脚本改用备用方法读时间，属正常。
- `RTC time: n/a`：Jetson 无电池 RTC，正常现象。
- locale 为 UTF-8。
- 登录提示中出现 `613 updates can be applied`：**不要执行 `apt upgrade`**，Jetson 使用 NVIDIA 定制内核，整包升级可能破坏系统。

⚠️ 待补充：首次开机的用户创建、sudo 配置、hostname 设定等具体步骤。

---

## 4. 网络与远程访问

✅ 实际使用方式：

- 从 Windows 用 WindTerm 通过 SSH 连接 `ssh qfrobot@192.168.3.130`。
- 用户习惯开多个标签页操作同一块板子 —— 这是后面 apt 锁冲突的直接原因。

**关键经验（务必遵守）**：

1. apt / colcon 等长任务运行期间，**不要重连 SSH，也不要开第二个窗口执行同类命令**。重连后旧会话的输出看不见，进程会变成孤儿继续持有锁。
2. 长任务一律用 `nohup ... &` 放后台，配合 `tail -f` 查看，避免断连中断。
3. WiFi 与串口设备节点（`/dev/ttyUSB*`、`/dev/ttyACM*`）无关，排查串口时不要被这个带偏。

⚠️ 待补充：IP 的获取方式（DHCP / 静态）、SSH 服务端配置、网络代理设置。

---

## 5. 依赖和工具安装

### 5.1 基础编译工具（✅ 已执行）

```bash
sudo apt update
sudo apt install curl ca-certificates software-properties-common git build-essential cmake
sudo add-apt-repository universe
```

### 5.2 更换 Ubuntu 软件源（✅ 已执行）

官方 `ports.ubuntu.com` 下载长期卡在 `0% [Waiting for headers]`，换成清华源后解决：

```bash
sudo cp /etc/apt/sources.list /etc/apt/sources.list.bak
sudo sed -i 's|http://ports.ubuntu.com/ubuntu-ports|http://mirrors.tuna.tsinghua.edu.cn/ubuntu-ports|g' /etc/apt/sources.list
sudo apt update
```

**NVIDIA 源（`repo.download.nvidia.com/jetson/... r36.4`，实际输出中也出现过 `.cn` 域名）不要改动** —— JetPack 驱动包依赖它。

### 5.3 安装 ROS 2 Humble（✅ 已执行）

按 ROS 官方 `ros2-apt-source` 方式（教程 B2）：

```bash
# 查询最新版本发布号
ROS_VER=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/ros-infrastructure/ros-apt-source/releases/latest | awk -F'/' '{print $NF}')
printf 'ROS apt source release = %s\n' "$ROS_VER"

# 下载并安装源描述包
DEB=$(mktemp --suffix=.deb) &&
curl -fL "https://github.com/ros-infrastructure/ros-apt-source/releases/download/${ROS_VER}/ros2-apt-source_${ROS_VER}.jammy_all.deb" -o "$DEB" &&
sudo dpkg -i "$DEB"

sudo apt update
sudo apt-get --no-remove install ros-humble-ros-base \
  python3-colcon-common-extensions python3-rosdep python3-vcstool
```

> 教程中还有一条 systemd/udev 强制升级命令，**本次主动跳过**：Jetson 是定制内核，除非 apt 明确报依赖冲突，否则不要执行。

### 5.4 Git 下载加速（✅ 已执行）

```bash
git config --global url."https://ghfast.top/https://github.com/".insteadOf "https://github.com/"
```

配置后照常写官方地址即可自动走镜像。撤销：

```bash
git config --global --unset url."https://ghfast.top/https://github.com/".insteadOf
```

### 5.5 关于 Fast DDS 依赖包（✅ 结论：不需要手动安装）

教程写的 `ros-humble-fastdds`、`ros-humble-fastdrps`（拼写错误）以及后续尝试的 `fastdds`、`fastcdr` 在源里都找不到：

```
E: Unable to locate package ros-humble-fastdds
E: Unable to locate package fastdds
```

**不影响结果**：`ros-humble-ros-base` 已带入所需库，后续 `colcon build` 正常完成。**不要**为了这个去加 PPA 或升级系统。

---

## 6. 环境与参数配置

### 6.1 `.bashrc` 环境加载（✅ 已执行并验证）

```bash
echo "source /opt/ros/humble/setup.bash" >> ~/.bashrc
echo "source ~/ros2_px4_ws/install/setup.bash" >> ~/.bashrc
```

`source /opt/ros/humble/setup.bash` 原本已存在（`grep -c` 返回 1），只需补工作区那行。验证方式：新开终端不敲任何 source，直接：

```bash
ros2 interface list | grep px4_msgs | head -3
```

能列出消息即自动加载生效。

### 6.2 rosdep 国内镜像（⚠️ 方案已给出，未确认是否执行）

`rosdep update` 因访问 GitHub 超时失败：

```
TimeoutError: The read operation timed out
ERROR: no sources directory exists on the system meaning rosdep has not yet been initialized.
```

中科大镜像方案（ ROS 官方 rosdistro 镜像站提供）：

```bash
sudo mkdir -p /etc/ros/rosdep/sources.list.d/
sudo curl -o /etc/ros/rosdep/sources.list.d/20-default.list \
  https://mirrors.ustc.edu.cn/rosdistro/rosdep/sources.list.d/20-default.list
sudo sed -i 's#raw.githubusercontent.com/ros/rosdistro/master#mirrors.ustc.edu.cn/rosdistro#g' \
  /etc/ros/rosdep/sources.list.d/20-default.list

export ROSDISTRO_INDEX_URL=https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml
rosdep update
echo 'export ROSDISTRO_INDEX_URL=https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml' >> ~/.bashrc
```

> 当前编译运行不依赖 rosdep，只有在用 `rosdep install` 自动装源码包依赖时才需要修好它。

### 6.3 飞控侧串口参数（待在 QGC 中复核）

历史项目经验（另一块板已验证有效）：

```
UXRCE_DDS_CFG  = 102      # TELEM2
SER_TEL2_BAUD  = 921600
```

操作方式：QGC → MAVLink 控制台（**只能在飞控控制台敲，不能在 Ubuntu shell 敲**）：

```
param set UXRCE_DDS_CFG 102
param set SER_TEL2_BAUD 921600
param save
reboot
```

⚠️ 待确认：本次这块飞控是否已经这样设置、TELEM2 是否被 MAVLink / 光流占用。同一端口不能同时交给多个功能。

### 6.4 Agent 可执行文件 PATH（可选，✅ 方案已给出）

源码编译出的 Agent 在 `bin/` 下，不在 PATH，`command -v MicroXRCEAgent` 无输出属正常。想直接敲命令：

```bash
mkdir -p ~/.local/bin
ln -s ~/ros2_px4_ws/install/microxrcedds_agent/bin/MicroXRCEAgent ~/.local/bin/MicroXRCEAgent
```

重新登录后生效。

---

## 7. 关键步骤和命令速查

### 7.1 拉取源码（✅ 已执行）

```bash
source /opt/ros/humble/setup.bash
sudo apt-get --no-remove install ros-humble-fastdds ros-humble-fastcdr \
  libspdlog-dev libasio-dev libtinyxml2-dev libssl-dev   # 注意：其中两个 ROS 包名无效，可跳过此步
mkdir -p ~/ros2_px4_ws/src && cd ~/ros2_px4_ws/src

git clone --depth 1 --branch release/1.17 https://github.com/PX4/px4_msgs.git
git clone --depth 1 --branch v2.4.2 https://github.com/eProsima/Micro-XRCE-DDS-Agent.git
```

> `PX4_VER` 必须按 QGC 中实际固件版本选择：本次查到 1.17.0 → `release/1.17`。

### 7.2 编译（✅ 已执行，最终为 Release 构建）

**最终采用：Release 后台编译（推荐全程复用这条）**

```bash
cd ~/ros2_px4_ws
source /opt/ros/humble/setup.bash
nohup env MAKEFLAGS=-j2 colcon build --symlink-install --parallel-workers 1 \
  --cmake-args -DCMAKE_BUILD_TYPE=Release \
  > ~/colcon_release.log 2>&1 &
tail -f ~/colcon_release.log
```

- `MAKEFLAGS=-j2` 限制**包内** make 并行，`--parallel-workers 1` 限制**包间**并行，两者防止 Jetson 内存不足（详见 §7.5）。
- `-DCMAKE_BUILD_TYPE=Release` 开启编译优化（`-O3`、`-DNDEBUG`），二进制更小、运行更快。
- 2026-12-16 执行结果：`Summary: 2 packages finished [7min 35s]`（改构建类型会让 CMake 缓存失效、全量重编，耗时比首次更长属正常）。
- 以后新增 offboard 节点、Mid-360 驱动、深度相机、SLAM 包，都放进 `~/ros2_px4_ws/src` 复用这条命令即可；只编某个包时加 `--packages-select <包名>`。

**历史：最初的默认（非 Release）构建**

前台编译（不推荐，SSH 断连会中断）：

```bash
cd ~/ros2_px4_ws
source /opt/ros/humble/setup.bash
colcon build --symlink-install --parallel-workers 1
```

后台方式（断连不影响）：

```bash
cd ~/ros2_px4_ws
source /opt/ros/humble/setup.bash
nohup colcon build --symlink-install --parallel-workers 1 > ~/colcon_build.log 2>&1 &
tail -f ~/colcon_build.log
```

结果：`Summary: 2 packages finished [2min 54s]`。这条是第一次跑通时的命令；最终工作区已被上面的 Release 构建覆盖，两者产物不冲突。

`tail -f` 是"跟着文件末尾实时显示新内容"，按 `Ctrl+C` 只停止查看，不影响后台编译。

> 教程给的 `-DUAGENT_SUPERBUILD=OFF -DUAGENT_USE_SYSTEM_FASTDDS=ON -DUAGENT_USE_SYSTEM_FASTCDR=ON ...` 参数**本次未使用，也不建议使用**：本机 apt 源没有可用的系统 Fast DDS 开发包（`fastdds` / `fastcdr` 均无法定位），指定 `USE_SYSTEM_*=ON` 会导致 CMake 配置失败。Release 优化与 `USE_SYSTEM_*` 是两回事：前者已采用，后者保持关闭。**不要为了改优化级别而完整照抄教程那条命令。**

### 7.3 启动 Agent（✅ UDP 模式验证过；串口模式待接线后执行）

```bash
source /opt/ros/humble/setup.bash
source ~/ros2_px4_ws/install/setup.bash

# UDP 模式（已验证）
~/ros2_px4_ws/install/microxrcedds_agent/bin/MicroXRCEAgent udp4 -p 8888

# 串口模式（待接线后执行，PORT/BAUD 按实际替换）
~/ros2_px4_ws/install/microxrcedds_agent/bin/MicroXRCEAgent \
  serial --dev <PORT> -b <BAUD> -v 4
```

例如（**不要照抄设备名**）：

```bash
MicroXRCEAgent serial --dev /dev/ttyTHS? -b 921600 -v 4
```

> Agent 是**独立可执行程序**，不是标准 ROS 节点，因此 `ros2 run micro_ros_agent micro_ros_agent` 会报 `Package 'micro_ros_agent' not found`。直接用全路径启动即可。

### 7.4 验证 ROS 2 话题（待接线后执行）

```bash
ros2 topic list -t | grep vehicle_status
timeout 10s ros2 topic echo "<实际的 VehicleStatus 话题全名>" \
  --qos-reliability best_effort --field timestamp
```

时间戳持续变化说明飞控 → Jetson 方向连通。再配合 QGC MAVLink 控制台的 `uxrce_dds_client status` 确认连接与时间同步。

### 7.5 编译优化的作用范围与取舍（✅ 已澄清）

**控制编译行为的参数分三层，不要混为一谈：**

| 层面 | 参数 | 本次采用 | 教程参数 | 说明 |
|------|------|----------|----------|------|
| 包与包之间 | `--parallel-workers 1` | ✅ | `--executor sequential` | 两者都是包间串行，等效 |
| 单个包内的 make | `MAKEFLAGS=-j2` | ✅（Release 编译时补上） | `CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2` | 未限制时包内可能开到 `-j8`，小内存板有 OOM 风险 |
| 编译优化级别 | `-DCMAKE_BUILD_TYPE=Release` | ✅（2026-12-16 采用） | 同左 | 未指定时通常无 `-O3` |

**Release 优化作用于谁：**

- 本次 Release 编译的是 **px4_msgs + Micro-XRCE-DDS-Agent**，优化只落在 Agent 这个"数据转发程序"上。
- **offboard 节点（`offboard_hover_v6.cpp`）当时还没编译**，它有自己独立的编译过程。真正给节点带来优化的是它自己编译时带上的 `-DCMAKE_BUILD_TYPE=Release`（用 §7.2 的命令即可）。
- 对自主飞行这类目标，计算负载分三层：
  - **感知层**（Mid-360 点云、深度相机 → FAST-LIO2 / LIO-SAM）计算最密集，`-O3` 与默认构建差距可能达数倍，**这里才是 Release 的真正价值所在**；
  - **决策层**（占据栅格、探索规划、投放状态机）中等负载；
  - **控制层**（offboard 节点、Agent 转发）轻量，瓶颈在串口波特率、设定点频率和 QoS，编译优化只是边际收益。

**"重编译"不等于"重装系统"：**

- 改编译参数只需 `colcon build` 重跑一遍，只替换编译出的二进制；源码、`.bashrc`、ROS、JetPack 全部保留，代价约数分钟。
- 烧录镜像重装系统是把整个环境推倒重来，代价数小时；本次及后续优化**都不需要**这么做。

> 结论：工作区已统一为 Release 构建，后续新增任何包都沿用 §7.2 命令即可，不必重装系统，也不必回头重编 Agent。

---

## 8. 验证结果（✅ 已确认；⚠️ 一项待复刻时核对）

| 验证项 | 命令 | 结果 |
|--------|------|------|
| ROS 2 版本 | `echo "$ROS_DISTRO"` / `ros2 pkg prefix rclcpp` | `humble` / `/opt/ros/humble` |
| 工作区编译（首次，默认构建） | 日志 Summary | `Summary: 2 packages finished [2min 54s]` |
| 工作区重编译（Release） | 日志 Summary | `Summary: 2 packages finished [7min 35s]`，`Finished <<< microxrcedds_agent [0.65s]`、`Finished <<< px4_msgs [7min 34s]` |
| Release 编译类型核对（⚠️ 命令已给出，未在对话中回传输出） | `grep CMAKE_BUILD_TYPE ~/ros2_px4_ws/build/<包名>/CMakeCache.txt` | 预期输出 `CMAKE_BUILD_TYPE:STRING=Release`，复刻时请自行确认 |
| install 内容 | `ls ~/ros2_px4_ws/install/` | 含 `setup.bash`、`px4_msgs`、`microxrcedds_agent` |
| px4_msgs | `ros2 interface list \| grep px4_msgs` | 列出大量 `px4_msgs/msg/...` |
| Agent 帮助 | `MicroXRCEAgent --help` | 正常打印参数说明 |
| Agent UDP | `MicroXRCEAgent udp4 -p 8888` | `running... \| port: 8888` |
| 环境自加载 | 新终端直接 `ros2 interface list ...` | 正常输出，无需手动 source |

---

## 9. 遇到的问题及解决方案

### 9.1 `N: Unable to locate package ros-humble-ros-base`

**原因**：尚未添加 ROS 2 apt 源。
**解决**：按 5.3 安装 `ros2-apt-source` 后 `sudo apt update`。

### 9.2 apt 锁冲突：`Waiting for cache lock ... held by process <PID>`

**原因**：多个 SSH 窗口同时执行 apt（本次出现 PID 4544 → 5400 接力持有锁；`ps aux` 还看到 pts/4、pts/5、pts/1、pts/2 多套重复进程）。
**解决**：

```bash
ps -p <PID> -o pid,etime,stat,cmd
sudo kill <PID>          # 不要直接 kill -9
sudo dpkg --configure -a # 修复 dpkg 状态
```

`dpkg: error: dpkg frontend lock was locked by another process` 下方的 `removing the lock file is always wrong` 是 dpkg 的**标准警告**，不是你做错了什么。**永远不要手动删除 `/var/lib/dpkg/lock-frontend`**。

### 9.3 重连 SSH 后看不到旧终端的 apt 进度

**现象**：进程还在跑（`ps` 看得到），但新会话看不到输出，命令排队刷屏。
**判断方法**：

```bash
sudo ls -lh --time-style=long-iso /var/cache/apt/archives/partial/
```

文件时间戳若都是几天/几个月前，说明进程根本没在下载（卡在 `0% [Waiting for headers]`），可判定卡死。

### 9.4 下载卡在 `0% [Waiting for headers]`

**原因**：国外源在国内访问慢。
**解决**：换清华源（见 5.2）。中科大、阿里云亦可，但换源后必须 `sudo apt update`。

### 9.5 `rosdep update` 超时

见 6.2，用中科大 rosdistro 镜像。`rosdep` 只是自动装依赖的工具，不影响本次编译和二进制运行。

### 9.6 教程包名错误导致 apt 整条失败

`ros-humble-fastdds` / `ros-humble-fastdrps` / `fastdds` / `fastcdr` 均 `Unable to locate package`。apt 是"要么全装要么全不装"，所以同行的 `libspdlog-dev` 等也没装上。**不影响编译结果**，无需处理。

### 9.7 SSH 断连导致 colcon 中断

**现象**：重连后 `ps -p <PID>` 只剩表头或 `install/` 为空/无 `setup.bash`。
**解决**：用 `nohup` 后台重跑（见 7.2），colcon 会复用已完成的编译产物，不会从零开始。

### 9.8 `tail: cannot open '.../stream_stderr.log'`

colcon 日志文件名是 `stdout_stderr.log`，不是 `stream_stderr.log`：

```bash
tail -f ~/ros2_px4_ws/log/latest_build/stdout_stderr.log
```

也可用 `ps -p <PID> -o pid,etime,time,cmd` 观察 CPU 时间 `TIME` 是否增长来判断是否真在干活。

### 9.9 `Package 'micro_ros_agent' not found`

源码编译的包名是 `microxrcedds_agent`，且 Agent 是独立二进制而非 ROS 节点。用 7.3 的全路径启动。

### 9.10 误触 `V` → `bash: V: command not found`

无害，忽略即可。

### 9.11 出现 `613 updates can be applied`

不要 `apt upgrade`。JetPack 定制内核与驱动，整包升级可能导致系统不可用。

### 9.12 Release 编译时的 CMake 警告（tinyxml2 / TinyXML2）

重编译日志里出现：

```
CMake Warning (dev) at .../FindPackageHandleStandardArgs.cmake:438 (message):
  The package name passed to `find_package_handle_standard_args` (tinyxml2)
  does not match the name of the calling package (TinyXML2) ...
This warning is for project developers.
```

**原因**：ROS 2 Humble 的 `fastrtps` 自带 CMake 模块中包名大小写不一致，属于上游历史问题。
**影响**：无。两个包仍正常 `Finished`；日志末尾 `1 package had stderr output: microxrcedds_agent` 指的就是这条警告，**不是错误**。如需消除可加 `-Wno-dev`，但非必需。

### 9.13 Release 重编译耗时明显变长

首次默认构建约 2min54s，改成 Release 后约 7min35s。
**原因**：改变 `CMAKE_BUILD_TYPE` 会让 CMake 缓存失效，触发全量重编，属正常现象，不是卡死。

---

## 10. 待补充清单

以下内容本次对话未涉及或未确认，复刻时需补齐：

1. **系统镜像烧录**：镜像版本、SDK Manager、烧录介质、首次引导全流程。
2. **载板硬件资料**：准确型号、引脚图、串口设备与物理引脚对应关系、电平匹配。
3. **串口接线**：TELEM2 ↔ Jetson 的具体接线（断电操作、TX/RX 交叉、共地、不接电源针）。
4. **飞控参数复核**：`UXRCE_DDS_CFG`、`SER_TEL2_BAUD` 当前值；TELEM2 是否被 MAVLink / 光流占用。
5. **rosdep 镜像修复是否执行**：6.2 方案已给出但未确认落地。
6. **串口模式 Agent 验证**：`serial --dev ... -b 921600` 尚未运行；`uxrce_dds_client status`、话题时间戳验证待做。
7. **offboard 节点编译与运行**：`offboard_hover_v6.cpp` 尚未放入工作区。注意旧代码中的 `kNavStateAutoLand = 18` 是按旧固件记录，1.17 新固件需用 `ros2 topic echo /fmu/out/vehicle_status` 实测 `nav_state` 枚举值后再确认。编译时用 §7.2 的 Release 命令。
8. **双向回执、冷启动连通性、持续负载测试**：教程 B5 提及，本次未做；服务名与目标系统 ID 必须与实际飞控匹配。
9. **Release 生效核对**：§8 中 `grep CMAKE_BUILD_TYPE .../CMakeCache.txt` 的命令已给出，但输出尚未在本次记录中回传，复刻时请自行确认。
10. **后续感知 / 规划包的安装与编译**：Mid-360 驱动、深度相机 SDK、FAST-LIO2、探索规划器等，见 §11，均尚未执行。

---

## 11. 后续规划：自主飞行探索与自主投放（⚠️ 尚未实施）

用户目标：在 Jetson 上接入 **Mid-360 激光雷达 + 深度相机**，实现自主飞行探索与自主投放快递。本节仅记录方向，具体型号、包版本、参数均待补充。

- **感知层**：Mid-360 的 ROS 2 驱动（如 `livox_ros_driver2`）、深度相机 ROS 2 驱动、SLAM（FAST-LIO2 / LIO-SAM 等）—— 计算最密集，编译时务必带 `-DCMAKE_BUILD_TYPE=Release`（见 §7.5）。
- **决策层**：占据栅格地图、自主探索规划、投放状态机 —— 与现有 offboard 控制对接。
- **控制层**：复用 `offboard_hover_v6.cpp`，按飞控实际固件核对 `nav_state` 枚举值。
- **共性做法**：所有新增包统一放进 `~/ros2_px4_ws/src`，用 §7.2 的 Release 命令编译，不必也不应重装系统。

⚠️ 待补充：硬件型号与采购状态、驱动与算法的具体版本、传感器安装位置与标定、投放机构接口、任务流程与安全边界。

---

## 附：本次未使用的教程命令（保留供参考）

```bash
# 教程给的"讲究版"编译参数 —— 本次未使用，因本机缺少系统 Fast DDS 开发包
CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2 colcon build --executor sequential \
  --cmake-args -DCMAKE_BUILD_TYPE=Release -DUAGENT_SUPERBUILD=OFF \
  -DUAGENT_USE_SYSTEM_FASTDDS=ON -DUAGENT_USE_SYSTEM_FASTCDR=ON \
  -DUAGENT_USE_SYSTEM_LOGGER=ON -DUAGENT_P2P_PROFILE=OFF -DUAGENT_BUILD_TESTS=OFF
```

其中 `--cmake-args -DCMAKE_BUILD_TYPE=Release`、`MAKEFLAGS=-j2` 与 `--parallel-workers 1` 已通过 §7.2 的最终命令采用并验证；`USE_SYSTEM_*=ON` 等参数因本机缺少系统 Fast DDS 开发包而保持关闭。**无需重跑本附录中的整条命令。**
