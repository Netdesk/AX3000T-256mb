#!/usr/bin/env bash
# 一条命令把编译套件推上 GitHub 并自动触发 Actions 编译
# 依赖：git + GitHub CLI（gh）。未登录会引导 gh auth login（浏览器授权，不接触你的密码）
set -euo pipefail

REPO="${REPO:-ax3000t-256m}"
GIT_NAME="${GIT_NAME:-ax3000t}"
GIT_EMAIL="${GIT_EMAIL:-ax3000t@users.noreply.github.com}"

cd "$(dirname "$0")"

command -v gh >/dev/null 2>&1 || {
  echo "缺少 GitHub CLI，请先安装：https://cli.github.com"
  echo "（macOS: brew install gh / Debian: sudo apt install gh / Windows: winget install GitHub.cli）"
  exit 1
}

gh auth status >/dev/null 2>&1 || gh auth login

if [ ! -d .git ]; then
  git init -q
  git branch -M main
fi

git add -A
if git diff --cached --quiet; then
  echo "无改动可提交"
else
  git -c user.name="$GIT_NAME" -c user.email="$GIT_EMAIL" \
      commit -q -m "AX3000T V1 + F50L2G41LB 256MiB ImmortalWrt build kit"
fi

if gh repo view "$REPO" >/dev/null 2>&1; then
  echo "仓库已存在，直接推送"
  git remote get-url origin >/dev/null 2>&1 || gh repo set-default "$REPO"
  git push -u origin main
else
  gh repo create "$REPO" --public --source . --remote origin --push
fi

echo
echo "推送完成，Actions 已自动开始编译。"
echo "查看进度： gh run watch"
echo "下载产物： gh run download -n immortalwrt-ax3000t-256m -D ./firmware"
