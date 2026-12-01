#!/bin/sh
# 重新应用本仓库自带的 feed 本地补丁。
#
# package/patches/<feed 名>/*.patch 会按目录名对应到 feeds/<feed 名>，
# 因为 ./scripts/feeds update 会重置 feed 工作区、把直接改在 feed 里的
# 本地修改无声丢掉。scripts/feeds 在 update/install 结束后会自动调用本
# 脚本，也可以手工执行；脚本是幂等的，重复运行只会报"已是最新"。
#
# 用法：./scripts/apply-feed-patches.sh

set -u

TOPDIR=$(cd "$(dirname "$0")/.." && pwd)
PATCH_ROOT="$TOPDIR/package/patches"

[ -d "$PATCH_ROOT" ] || exit 0

applied=0
skipped=0
failed=0

for feed_dir in "$PATCH_ROOT"/*/; do
	[ -d "$feed_dir" ] || continue
	feed=$(basename "$feed_dir")
	target="$TOPDIR/feeds/$feed"

	if [ ! -d "$target" ]; then
		echo "apply-feed-patches: 跳过 $feed（feeds/$feed 尚未安装）"
		continue
	fi

	for p in "$feed_dir"*.patch; do
		[ -f "$p" ] || continue
		name=${p#"$PATCH_ROOT"/}

		if [ -d "$target/.git" ]; then
			if git -C "$target" apply -R --check "$p" >/dev/null 2>&1; then
				skipped=$((skipped + 1))
				continue
			fi
			if git -C "$target" apply --check "$p" >/dev/null 2>&1 &&
			   git -C "$target" apply "$p"; then
				echo "apply-feed-patches: 已应用 $name"
				applied=$((applied + 1))
			else
				echo "apply-feed-patches: 应用失败 $name —— feed 内容可能已变更，请手工核对该补丁" >&2
				failed=$((failed + 1))
			fi
		else
			# src-link 等非 git 检出的 feed：退回 patch(1)，-N 跳过已应用的块
			if patch -p1 -N --dry-run -d "$target" -i "$p" >/dev/null 2>&1; then
				patch -p1 -N -d "$target" -i "$p" >/dev/null &&
					echo "apply-feed-patches: 已应用 $name" &&
					applied=$((applied + 1))
			elif patch -p1 -R --dry-run -d "$target" -i "$p" >/dev/null 2>&1; then
				skipped=$((skipped + 1))
			else
				echo "apply-feed-patches: 应用失败 $name —— feed 内容可能已变更，请手工核对该补丁" >&2
				failed=$((failed + 1))
			fi
		fi
	done
done

echo "apply-feed-patches: 新应用 $applied，已是最新 $skipped，失败 $failed"
[ "$failed" -eq 0 ] || exit 1
