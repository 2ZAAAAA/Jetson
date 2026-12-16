#!/usr/bin/env bash
# 在 Jetson 的普通用户 Bash 中运行，或整段粘贴到 WindTerm。
(
  set -eo pipefail
  if (( EUID == 0 )); then
    echo '请以 Jetson 普通用户运行，不要用 sudo 启动整份脚本。' >&2
    exit 1
  fi
  if [[ ! -r /opt/ros/humble/setup.bash ]]; then
    echo '未找到 /opt/ros/humble/setup.bash，请检查是否在目标 Jetson 上。' >&2
    exit 1
  fi
  source /opt/ros/humble/setup.bash
  if ! command -v rosdep >/dev/null; then
    sudo apt-get update
    sudo apt-get --no-remove install python3-rosdep
  fi
  rosdep --version

  # 保留已有可用配置。只在本脚本管理的 Humble 目录内处理旧源。
  check_humble_index() {
    rosdep update --rosdistro humble &&
    rosdep resolve builtin_interfaces --rosdistro humble
  }
  sys=/etc/ros/rosdep/sources.list.d
  mirror=https://mirrors.ustc.edu.cn/rosdistro
  dir="$HOME/.config/rosdep/ustc-humble"
  if [[ "${ROSDEP_SOURCE_PATH:-}" != "$dir" ]] &&
     { [[ -n "${ROSDEP_SOURCE_PATH:-}" ]] || compgen -G "$sys/*.list" >/dev/null; }; then
    if check_humble_index; then
      echo 'rosdep OK，现有索引可用，未改源。'
      exit 0
    fi
    if [[ -n "${ROSDEP_SOURCE_PATH:-}" ]]; then
      echo '检测到自定义 ROSDEP_SOURCE_PATH，已保留。请核对上面的更新错误。' >&2
      exit 1
    fi
    for list in "$sys"/*.list; do
      if [[ "$list" != "$sys/20-default.list" ]]; then
        echo '检测到额外的系统规则，已保留。请核对上面的更新错误。' >&2
        exit 1
      fi
    done
  fi

  mkdir -p "$dir"
  file="$dir/20-default.list"
  if [[ -L "$file" ]]; then
    echo "清单是符号链接，保留原文件，请核对 $file。" >&2
    exit 1
  fi
  if [[ -e "$file" ]]; then
    input="$file"
  else
    temp=$(mktemp "$dir/.download.XXXXXX")
    trap 'rm -f -- "$temp"' EXIT
    curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 8 --max-time 35 \
      "$mirror/rosdep/sources.list.d/20-default.list" |
      sed "s|https://raw.githubusercontent.com/ros/rosdistro/master/|$mirror/|g" > "$temp"
    input="$temp"
  fi
  for key in base python ruby; do
    grep -Fxq "yaml $mirror/rosdep/$key.yaml" "$input" || {
      echo '镜像清单校验未通过，停止配置。' >&2
      exit 1
    }
  done
  # rosdep 0.27.0 在筛选发行版前会单独下载 Fuerte 的旧平台数据。
  # 仅注释该项。首次修复旧清单时保留备份，重复运行不重复注释。
  fuerte='^[[:space:]]*gbpdistro[[:space:]]+https://mirrors\.ustc\.edu\.cn/rosdistro/releases/fuerte\.yaml[[:space:]]+fuerte([[:space:]]|$)'
  if grep -Eq "$fuerte" "$input"; then
    if [[ "$input" == "$file" ]]; then
      backup=$(mktemp "$file.before-fuerte.XXXXXX")
      cp -- "$file" "$backup"
      echo "已备份 $backup"
    fi
    sed -E -i "s@($fuerte)@# \\1@" "$input"
  fi
  if [[ "$input" != "$file" ]]; then
    mv -- "$input" "$file"
  fi
  export ROSDEP_SOURCE_PATH="$dir"
  export ROSDISTRO_INDEX_URL="$mirror/index-v4.yaml"
  check_humble_index

  # 只有索引更新和依赖解析都成功后，才为后续交互式 Bash 保存这两个变量。
  rc="$HOME/.bashrc"
  marker='# Jetson rosdep Humble (USTC)'
  if ! grep -Fqx "$marker" "$rc" 2>/dev/null; then
    if [[ -f "$rc" ]]; then
      backup=$(mktemp "$HOME/.bashrc.before-rosdep.XXXXXX")
      cp -- "$rc" "$backup"
      echo "已备份 $backup"
    fi
    printf '\n%s\n%s\n%s\n' "$marker" \
      'export ROSDEP_SOURCE_PATH="$HOME/.config/rosdep/ustc-humble"' \
      'export ROSDISTRO_INDEX_URL=https://mirrors.ustc.edu.cn/rosdistro/index-v4.yaml' >> "$rc"
  fi
  echo 'rosdep OK，Humble 索引与 builtin_interfaces 已验证。新开 SSH 终端会加载用户级镜像。'
)
