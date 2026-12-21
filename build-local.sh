#!/usr/bin/env bash
# 在本地 Linux 机器上编译带 256MiB SPI-NAND 支持的 ImmortalWrt（AX3000T V1 / ubootmod 布局）
# 需求：>=4 核、>=8GB 内存、>=30GB 空闲磁盘、能访问 github.com 与 downloads.immortalwrt.org
set -euo pipefail

SRC_DIR="${SRC_DIR:-$PWD/immortalwrt}"
BRANCH="${BRANCH:-master}"
KIT_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCH="$KIT_DIR/ci/immortalwrt-ax3000t-ubootmod-256m.patch"

echo "==> 检查磁盘"
avail=$(df -Pk "$(dirname "$SRC_DIR")" | awk 'NR==2 {print int($4/1024/1024)}')
[ "$avail" -ge 28 ] || { echo "磁盘不足：${avail}GB 可用，至少需要 28GB"; exit 1; }

if [ ! -d "$SRC_DIR/.git" ]; then
  echo "==> 克隆 immortalwrt ($BRANCH)"
  git clone --depth 1 -b "$BRANCH" https://github.com/immortalwrt/immortalwrt.git "$SRC_DIR"
fi
cd "$SRC_DIR"

echo "==> 应用 256MiB 补丁"
if git apply --check "$PATCH"; then
  git apply "$PATCH"
elif git apply --check --reverse "$PATCH"; then
  echo "补丁已在源码树中，跳过"
else
  echo "补丁无法应用，请检查分支是否为 $BRANCH"; exit 1
fi
git --no-pager diff --stat

echo "==> feeds"
./scripts/feeds update -a
./scripts/feeds install -a

echo "==> 配置"
cp "$KIT_DIR/seeds/ax3000t_256m.config" .config
make defconfig
grep -q '^CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_xiaomi_mi-router-ax3000t-ubootmod=y' .config \
  || { echo "设备未选中，检查 seeds 配置"; exit 1; }
grep -E '^(CONFIG_TARGET_mediatek_filogic|CONFIG_TARGET_DEVICE_.*xiaomi)' .config

echo "==> 下载"
make -j8 download || make -j1 download

echo "==> 编译（首次约 1.5-3 小时，视 CPU）"
make -j"$(( $(nproc) + 1 ))" V=s

echo
echo "==> 产物："
ls -lh bin/targets/mediatek/filogic/
( cd bin/targets/mediatek/filogic && sha256sum * > sha256sums.txt && cat sha256sums.txt )
