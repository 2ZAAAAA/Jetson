# Jetson Orin NX 上 ROS 2 Humble 与 PX4 的两种编译方式对比

**保留现有工作区，无需重装或重编。** 两个包的 CMake 缓存均为 `Release`。在本次终端环境中，Agent 使用 ROS 2 Humble 提供的 Fast DDS 和 Fast CDR，消息接口可见，Agent 已能启动并监听 UDP 8888。

本文对比 2026-12-16 的实机记录和一套显式指定依赖的参考方案。只有方案 A 在这台板上完成了构建与检查。没有方案 B 的对照二进制或性能测试数据。

> **对搭建记录的更正**　早期记录根据 APT 的报错推测系统缺少 DDS 库，且将 Release 标为待确认。后续检查证实，两个 DDS 系统库开关均为 `ON`，两个包的 Release 构建类型也已确认。详见[实机证据](#evidence)。

[方案差异](#comparison) · [编译命令](#commands) · [实机证据](#evidence) · [rosdep 的作用](#using-rosdep) · [只读复核](#verify)

| 环境项 | 本次记录 |
| --- | --- |
| 设备与系统 | NVIDIA Jetson Orin NX，Ubuntu 22.04.5 LTS，arm64，L4T R36.4.3 |
| ROS 2 | Humble，`ros-humble-ros-base`，安装前缀 `/opt/ros/humble` |
| 固件与消息包 | PX4 1.17.0，`px4_msgs` 分支 `release/1.17` |
| 通信代理 | Micro-XRCE-DDS-Agent `v2.4.2`，包名 `microxrcedds_agent` |
| 工作区 | `~/ros2_px4_ws` |

<a name="comparison"></a>
## 1. 两种方式差在哪里

**方案 A** 使用源码仓库提供的 colcon 配置，命令行只指定 Release、并行度和安装方式。**方案 B** 在命令行显式选择 Agent 的依赖和功能。两套方案都使用 colcon 和 CMake。

| 对比项 | A · 本机实测 | B · 参考方案 | 实际影响 |
| --- | --- | --- | --- |
| 构建类型 | 两个包均为 `Release` | 指定 `Release` | 构建目标相同。耗时和二进制大小不能由此推定 |
| Fast DDS / Fast CDR | 两项 `USE_SYSTEM` 均为 `ON` | 显式指定两项 `ON` | 本机已达到复用 Humble 库的目标 |
| `UAGENT_SUPERBUILD` | 最终缓存为 `OFF` | 从开始就指定 `OFF` | 最终值相同，依赖准备过程可能不同 |
| `UAGENT_USE_SYSTEM_LOGGER` | `OFF`，实际解析到系统 spdlog | `ON`，要求使用系统提供的库 | 依赖选择策略不同，本机已找到系统库 |
| `UAGENT_P2P_PROFILE` | `ON` | `OFF` | A 保留 P2P 功能，额外链接 XRCE Client 和 Micro CDR |
| `UAGENT_BUILD_TESTS` | 此次未回读 | `OFF` | 无法确认本机最终值 |
| 包间并行 | `--parallel-workers 1` | `--executor sequential` | 前者在并行执行器下限制为一个工作进程，后者直接串行 |
| 包内并行 | `MAKEFLAGS=-j2` | 另设 `CMAKE_BUILD_PARALLEL_LEVEL=2` | 控制构建时的并发。不会限制程序运行时的线程数 |
| 安装方式 | `--symlink-install` | 普通安装 | A 在支持时使用符号链接。迁移时单独复制 `install/` 可能丢失链接目标 |
| SSH 长任务 | `nohup` 后台执行并记录日志 | 前台执行 | 影响任务管理，不改变编译优化级别 |

日常开发可继续使用 A。若需要明确关闭 P2P，或要求构建时只使用预装依赖，可考虑 B。选择 B 前须核对系统依赖。两条构建命令是替代方案，无需依次执行。

有关选项的定义见 [colcon 安装方式](https://colcon.readthedocs.io/en/released/reference/verb/build.html)、[执行器参数](https://colcon.readthedocs.io/en/released/reference/executor-arguments.html)和 [Agent v2.4.2 的 CMake 配置](https://github.com/eProsima/Micro-XRCE-DDS-Agent/blob/v2.4.2/CMakeLists.txt#L20-L39)。

<a name="commands"></a>
## 2. 两条构建命令

以下命令用于复刻已有源码和依赖的工作区。现有环境只需要核对结果时，直接看[第 5 节](#verify)。

### 方案 A · 实际执行的 Release 构建

```bash
cd ~/ros2_px4_ws
source /opt/ros/humble/setup.bash
nohup env MAKEFLAGS=-j2 colcon build --symlink-install --parallel-workers 1 \
  --cmake-args -DCMAKE_BUILD_TYPE=Release \
  > ~/colcon_release.log 2>&1 &
tail -f ~/colcon_release.log
```

在这个命令组合中，按 `Ctrl+C` 会停止查看日志。后台构建继续运行。再次执行该命令会覆盖同名日志。

### 方案 B · 显式指定 Agent 构建选项

```bash
cd ~/ros2_px4_ws
source /opt/ros/humble/setup.bash
CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2 colcon build --executor sequential \
  --cmake-args -DCMAKE_BUILD_TYPE=Release -DUAGENT_SUPERBUILD=OFF \
  -DUAGENT_USE_SYSTEM_FASTDDS=ON -DUAGENT_USE_SYSTEM_FASTCDR=ON \
  -DUAGENT_USE_SYSTEM_LOGGER=ON -DUAGENT_P2P_PROFILE=OFF -DUAGENT_BUILD_TESTS=OFF
```

参考方案事先检查或安装系统依赖。原方案中的 `rosdep install` 使用了 `--skip-keys 'fastcdr fastrtps'`，因为这两项计划单独交给 APT 处理。跳过依赖键只影响 rosdep 的解析和安装，不会改变 CMake 的 DDS 选项。

<a name="evidence"></a>
## 3. 从实机输出判断编译结果

### 3.1 命令行没写的 DDS 参数从哪里来

Agent v2.4.2 仓库自带 [`colcon.pkg`](https://github.com/eProsima/Micro-XRCE-DDS-Agent/blob/v2.4.2/colcon.pkg)。[colcon 会读取包级配置](https://colcon.readthedocs.io/en/released/user/configuration.html#colcon-pkg-files)。本次 `build/microxrcedds_agent/cmake_args.last` 中的参数按行展开如下。

```text
-DCMAKE_BUILD_TYPE=Release
-DUAGENT_ISOLATED_INSTALL=OFF
-DUAGENT_USE_SYSTEM_FASTCDR=ON
-DUAGENT_USE_SYSTEM_FASTDDS=ON
```

第一项来自命令行，后三项与版本库的包级配置一致。只看命令行会漏掉这两个 DDS 开关。

`UAGENT_SUPERBUILD` 还需区分初始参数和最终缓存。上游 [SuperBuild.cmake](https://github.com/eProsima/Micro-XRCE-DDS-Agent/blob/v2.4.2/cmake/SuperBuild.cmake#L218-L230) 在配置 Agent 主项目时也会传入 `OFF`。仅凭最终缓存，无法断定首次配置时完全没有使用 SuperBuild。

### 3.2 实际找到了哪些库

| 组件 | 本机软件包版本 | 当前环境下 `ldd` 解析到的路径 |
| --- | --- | --- |
| Fast DDS | `ros-humble-fastrtps` 2.6.12 | `/opt/ros/humble/lib/libfastrtps.so.2.6` |
| Fast CDR | `ros-humble-fastcdr` 1.0.29 | `/opt/ros/humble/lib/libfastcdr.so.1` |
| spdlog | 未单独查询软件包版本 | `/lib/aarch64-linux-gnu/libspdlog.so.1` |

此前 APT 找不到 `ros-humble-fastdds` 等名称。本机实际安装的是 `ros-humble-fastrtps` 和 `ros-humble-fastcdr`，与 [Humble 的 Debian 包定义](https://github.com/ros2-gbp/fastdds-release/blob/debian/humble/jammy/fastrtps/debian/control)相符。两项 CMake 查找路径也都位于 `/opt/ros/humble` 下。

工作区还提供了 `libmicroxrcedds_agent.so.2.4`、`libmicroxrcedds_client.so.2.4` 和 `libmicrocdr.so.2.0`。这里的 Micro CDR 和上一表的 Fast CDR 是不同的库。本次检查没有出现 `not found`。

### 3.3 两次构建耗时说明了什么

| 构建记录 | 总耗时 | Agent | px4_msgs |
| --- | ---: | ---: | ---: |
| 首次未显式指定构建类型 | 2 分 54 秒 | 未单列 | 未单列 |
| 再次显式指定 Release | 7 分 35 秒 | 0.65 秒 | 7 分 34 秒 |

第二次几乎全部时间花在 `px4_msgs`。该包会[生成 ROS 接口和类型支持代码](https://github.com/PX4/px4_msgs/blob/release/1.17/CMakeLists.txt#L17-L34)，其中也有需要编译的库。Agent 主项目在单配置构建且未指定类型时[默认选择 Release](https://github.com/eProsima/Micro-XRCE-DDS-Agent/blob/v2.4.2/CMakeLists.txt#L113-L120)。首次构建的实际缓存未留存。

事后回读确认两个包的 `CMAKE_BUILD_TYPE` 均为 `Release`。这些数据无法证明两包都经历了全量重编，也不能用来比较运行速度。今后新增节点的构建类型应单独核对。

<a name="using-rosdep"></a>
## 4. rosdep 有多重要

[rosdep](https://github.com/ros2/ros2_documentation/blob/humble/source/Tutorials/Intermediate/Rosdep.rst) 负责把 ROS 软件包声明的依赖转换成当前系统可以安装的软件包。例如，[`px4_msgs/package.xml`](https://github.com/PX4/px4_msgs/blob/release/1.17/package.xml) 声明依赖 `builtin_interfaces`。rosdep 可以查到它在当前 ROS 发行版和操作系统下对应的包，检查是否已安装，并在请求安装时调用 APT 等工具补齐缺项。

| 工具 | 负责什么 |
| --- | --- |
| rosdep | 读取依赖声明、检查缺项、安排安装 |
| APT | 在 Ubuntu 上下载、安装和管理系统软件包 |
| colcon / CMake | 组织工作区构建、查找库、编译和安装产物 |

本次曾遇到 `rosdep update` 超时和源目录未初始化的提示。后续修复状态未确认。现有两个包已经完成构建，已安装的 Agent 启动时无需运行 rosdep。

- **继续使用已有程序**　无需为 rosdep 的历史报错重编。修复索引本身也不会触发重新编译。
- **添加驱动、算法包或迁移到新板**　建议优先恢复 rosdep，便于发现当前板上已有、其他机器上可能缺失的依赖。
- **检查范围**　rosdep 依赖正确的 `package.xml` 声明。厂商 SDK、未声明的库和仅在 CMake 中查找的依赖仍需单独核对。

<details>
<summary>以后新增源码包时如何检查依赖（可选，未作为本次已执行步骤）</summary>

先查看工具版本和已有的源配置。

```bash
rosdep --version
ls -l /etc/ros/rosdep/sources.list.d/
```

只有在工具已安装、系统尚未初始化且没有现成的源配置时，才执行一次初始化。已有 `20-default.list` 或自定义源时，跳过此步并核对现有配置。

```bash
sudo rosdep init
```

使用普通用户更新本地索引。更新成功后，在工作区检查依赖。

```bash
source /opt/ros/humble/setup.bash &&
cd ~/ros2_px4_ws &&
rosdep update --rosdistro humble &&
rosdep check --from-paths src --ignore-src --rosdistro humble
```

如果更新超时，先检查网络和索引来源。若检查报告缺包，可先预览安装计划。以下命令使用 [`--simulate`](https://github.com/ros-infrastructure/rosdep/blob/master/src/rosdep2/main.py)，不会安装软件。

```bash
rosdep install --from-paths src --ignore-src --rosdistro humble --simulate
```

仅在确认需要这些依赖并核对安装计划后，才执行实际安装。已经满足依赖时可跳过。

```bash
rosdep install --from-paths src --ignore-src --rosdistro humble
```

</details>

<a name="verify"></a>
## 5. 只读复核

在已加载 ROS 2 和工作区环境的 Jetson 终端中运行。下面只查看构建记录和本机可信 Agent 的动态库解析结果，不需要 `sudo`，不会启动构建。

```bash
(
  cd "$HOME/ros2_px4_ws" || exit 1
  cat build/microxrcedds_agent/cmake_args.last
  echo
  grep -HE '^(CMAKE_BUILD_TYPE|UAGENT_(SUPERBUILD|P2P_PROFILE|BUILD_TESTS|USE_SYSTEM_.*)|fastrtps_DIR|fastcdr_DIR|spdlog_DIR):' \
    build/microxrcedds_agent/CMakeCache.txt build/px4_msgs/CMakeCache.txt
  dpkg -l | grep -E 'ros-humble-(fastrtps|fastcdr)'
  ldd install/microxrcedds_agent/bin/MicroXRCEAgent \
    | grep -Ei 'fastrtps|fastdds|fastcdr|spdlog|microxrcedds|microcdr|not found'
)
```

**验证范围**　已验证消息接口可见、两个包的 Release 缓存、当前环境的动态库解析和 Agent 的 UDP 监听。实际飞控串口、持续消息收发、双向通信及冷启动自启仍待验证。以上构建结果不能替代这些测试。
