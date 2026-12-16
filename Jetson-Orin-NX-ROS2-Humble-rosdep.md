# Jetson Orin NX 上的 rosdep 配置与验证（ROS 2 Humble）

**2026-12-16 实测通过。** Jetson 使用中科大镜像更新了 Humble 依赖索引，并将 `builtin_interfaces` 成功解析为 Ubuntu 软件包 `ros-humble-builtin-interfaces`。已有 ROS 2 和工作区无需重装或重编。

| 项目 | 本次环境 |
| --- | --- |
| 硬件与系统 | NVIDIA Jetson Orin NX，Ubuntu 22.04.5 LTS，arm64 |
| ROS 2 | Humble，安装目录 `/opt/ros/humble` |
| rosdep | `0.27.0` |
| 操作终端 | Windows 通过 WindTerm 登录 Jetson，在板端 Bash 执行 |
| 配置范围 | 当前用户的规则清单、索引缓存和 `~/.bashrc` |

**使用方法**　首次配置从[第 1 节](#prepare)开始。已有中科大清单、只遇到 `fuerte.yaml` 超时，可直接看[第 3 节](#repair)。已看到 `rosdep OK` 时无须重复配置，可在[第 5 节](#verify)复查。

<a name="prepare"></a>
## 1. 确认 rosdep 已安装

rosdep 读取 ROS 软件包在 `package.xml` 中声明的依赖，根据操作系统和 ROS 发行版查找对应的软件包。更新索引、查询包名与实际安装依赖是三个独立操作。参见 [ROS 2 Humble 的 rosdep 教程](https://github.com/ros2/ros2_documentation/blob/humble/source/Tutorials/Intermediate/Rosdep.rst)。

以下命令均在 **Jetson 的 Bash 终端**中执行。使用日常开发账号登录，`$HOME` 指该账号的主目录。

```bash
source /opt/ros/humble/setup.bash
rosdep --version
```

本机输出 `0.27.0`，已具备 rosdep。此前遇到过下载超时和源目录未初始化的提示，因此接下来只处理规则清单与索引。

<details>
<summary>仅限新设备提示 rosdep 命令不存在时安装</summary>

本次实机已有该工具，复刻时仅在缺少命令的情况下执行此分支。

```bash
sudo apt-get update
sudo apt-get --no-remove install python3-rosdep
rosdep --version
```

</details>

<a name="mirror"></a>
## 2. 为当前用户配置中科大镜像

本次同时配置了规则清单和发行版索引。清单文件中的原始地址也需要替换，单独设置 `ROSDISTRO_INDEX_URL` 无法改写这些地址。镜像地址参考[中科大 ROS distributions 使用说明](https://mirrors.ustc.edu.cn/help/rosdistro.html)。

| 变量或文件 | 作用 |
| --- | --- |
| `ROSDEP_SOURCE_PATH` | 指定 rosdep 读取规则清单的目录，本次为 `$HOME/.config/rosdep/ustc-humble` |
| `20-default.list` | 指向 `base.yaml`、`python.yaml`、`ruby.yaml` 等依赖规则 |
| `ROSDISTRO_INDEX_URL` | 指向 `https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml` |
| `~/.ros/rosdep/sources.cache` | 本机更新后生成的用户缓存 |

本次采用用户级配置，未改写 `/etc/ros/rosdep/sources.list.d/`。该账号设置 `ROSDEP_SOURCE_PATH` 后会优先按指定的目录列表读取规则。若已有自定义源，请先核对是否需要保留这些规则。

### 2.1 首次创建清单

以下命令从本次安装脚本中整理而来，已有清单时保留原文件。单独使用本文即可完成配置，无需另行下载脚本。

```bash
(
  set -eo pipefail
  mirror=https://mirrors.ustc.edu.cn/rosdistro
  dir="$HOME/.config/rosdep/ustc-humble"
  file="$dir/20-default.list"
  mkdir -p "$dir"
  if [[ -L "$file" ]]; then
    echo "清单为符号链接，请先核对 $file" >&2
    exit 1
  fi
  if [[ ! -e "$file" ]]; then
    tmp=$(mktemp "$dir/.download.XXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    curl -fsSL --proto '=https' --proto-redir '=https' \
      --connect-timeout 8 --max-time 35 \
      "$mirror/rosdep/sources.list.d/20-default.list" |
      sed "s|https://raw.githubusercontent.com/ros/rosdistro/master/|$mirror/|g" > "$tmp"
    for key in base python ruby; do
      grep -Fxq "yaml $mirror/rosdep/$key.yaml" "$tmp" || {
        echo "清单缺少有效的 $key.yaml 条目，停止写入。" >&2
        exit 1
      }
    done
    mv -- "$tmp" "$file"
  fi
  cat "$file"
)
```

确认清单中的规则指向 `https://mirrors.ustc.edu.cn/rosdistro/` 后继续。如果下载或校验失败，先处理报错。

### 2.2 首次更新为什么失败

第一次执行 `rosdep update --rosdistro humble` 时，四份 YAML 规则都已成功读取，也出现了 `Add distro "humble"` 和 `updated cache`，但最后仍有以下错误。复刻时无需重新触发错误，直接进入第 3 节。

```text
ERROR: unable to process source [https://mirrors.ustc.edu.cn/rosdistro/releases/fuerte.yaml]:
    Failed to download target platform data for gbpdistro:
    The read operation timed out
ERROR: Not all sources were able to be updated.
```

原因是 [rosdep 0.27.0 的更新流程](https://github.com/ros-infrastructure/rosdep/blob/0.27.0/src/rosdep2/sources_list.py#L425-L475) 会先处理清单里的旧版 `gbpdistro` 条目，随后才按 `--rosdistro humble` 筛选发行版。Fuerte 条目会额外请求[旧平台数据](https://github.com/ros-infrastructure/rosdep/blob/0.27.0/src/rosdep2/rep3.py#L31-L55)，这一步超时导致本次更新返回失败。仅看到缓存更新提示还不足以判断成功。

<a name="repair"></a>
## 3. 停用 Fuerte 条目并保存配置

下面是本次实机成功执行的修复流程。它只处理当前用户的 Humble 专用清单，保留原有 YAML 规则。整个代码块在同一个 Jetson Bash 终端执行，更新和解析均使用普通用户权限。

```bash
export ROSDEP_SOURCE_PATH="$HOME/.config/rosdep/ustc-humble"
export ROSDISTRO_INDEX_URL=https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml

(
  set -e
  f="$ROSDEP_SOURCE_PATH/20-default.list"
  cp -n "$f" "$f.bak"
  sed -i '/^gbpdistro .*\/releases\/fuerte\.yaml[[:space:]]/s/^/# /' "$f"

  rosdep update --rosdistro humble
  rosdep resolve builtin_interfaces --rosdistro humble

  if ! grep -Fxq '# Jetson rosdep Humble (USTC)' ~/.bashrc; then
    cp ~/.bashrc "$(mktemp "$HOME/.bashrc.before-rosdep.XXXXXX")"
    printf '\n%s\n%s\n%s\n' \
      '# Jetson rosdep Humble (USTC)' \
      'export ROSDEP_SOURCE_PATH="$HOME/.config/rosdep/ustc-humble"' \
      'export ROSDISTRO_INDEX_URL=https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml' >> ~/.bashrc
  fi

  echo 'rosdep OK'
)
```

- `20-default.list.bak` 保留首次手动修复前的清单。修复仅在 Fuerte 那一行前加上 `#`。
- 两条 `export` 立即作用于当前终端。后面的子 Shell 在更新或解析失败时退出，避免把失败配置写入启动文件。
- 两项验证成功后，如果 `~/.bashrc` 中尚无对应标记，则先备份到 `~/.bashrc.before-rosdep.XXXXXX`，再追加两条环境变量。`XXXXXX` 由 `mktemp` 替换为随机字符。
- 配套脚本 `Jetson-rosdep-Humble.sh` 后来已整合此修复。脚本修复旧清单时使用 `20-default.list.before-fuerte.XXXXXX` 作为备份名。脚本与本文的手动方式任选其一。

## 4. 实机验证结果

以下为成功日志节选，已将用户名替换为 `<用户名>`，省略其他发行版的跳过提示。

```text
reading in sources list data from /home/<用户名>/.config/rosdep/ustc-humble
Hit https://mirrors.ustc.edu.cn/rosdistro/rosdep/osx-homebrew.yaml
Hit https://mirrors.ustc.edu.cn/rosdistro/rosdep/base.yaml
Hit https://mirrors.ustc.edu.cn/rosdistro/rosdep/python.yaml
Hit https://mirrors.ustc.edu.cn/rosdistro/rosdep/ruby.yaml
Query rosdistro index https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml
Add distro "humble"
updated cache in /home/<用户名>/.ros/rosdep/sources.cache
#apt
ros-humble-builtin-interfaces
rosdep OK
```

| 终端内容 | 如何判断 |
| --- | --- |
| `Skip distro … different from requested "humble"` | 正常，命令只要求更新 Humble |
| `Add distro "humble"`、`updated cache` 且末尾没有更新错误 | Humble 索引已写入用户缓存 |
| `#apt` 和 `ros-humble-builtin-interfaces` | `builtin_interfaces` 已成功解析到对应的 APT 包名 |
| 最后一行 `rosdep OK` | 修复脚本执行到了末尾。这行由脚本输出 |

本次验证覆盖索引更新和一个依赖键的解析。没有执行整个工作区的依赖安装，也没有重新编译 `px4_msgs` 或 Agent。

<a name="verify"></a>
## 5. 新开 SSH 会话后复查

这一步用于检查新会话是否自动加载镜像配置，本次截图尚未覆盖。新开一个交互式 Bash 会话，**先不要手动执行 `export` 或重新加载 `~/.bashrc`**。

```bash
printenv ROSDEP_SOURCE_PATH ROSDISTRO_INDEX_URL
rosdep resolve builtin_interfaces --rosdistro humble
```

预期依次看到用户清单目录、中科大索引地址和包名解析结果。

```text
/home/<用户名>/.config/rosdep/ustc-humble
https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml
#apt
ros-humble-builtin-interfaces
```

日后需要刷新 Humble 依赖数据时，以普通用户执行以下命令即可，无需重复初始化和修改清单。

```bash
rosdep update --rosdistro humble
```
