# feed 本地补丁

`./scripts/feeds update` 会把 feed 工作区重置到远端状态，直接改在 `feeds/` 里的
本地修改会被无声丢掉（`feeds/` 本身也被 `.gitignore` 排除，无法提交到本仓库）。
需要长期携带的 feed 改动统一以补丁形式放在这里：

```
package/patches/<feed 名>/<描述>.patch     # 对应 feeds/<feed 名>
```

补丁用相对 feed 根目录的 `-p1` 路径生成，例如：

```sh
git -C feeds/passwall_packages diff -- v2ray-plugin/Makefile \
    > package/patches/passwall_packages/v2ray-plugin-use-golang1.27.patch
```

`./scripts/apply-feed-patches.sh` 负责应用，且是幂等的（已应用则跳过）。
`./scripts/feeds update|install` 结束时会自动调用它，手工执行也可以：

```sh
./scripts/apply-feed-patches.sh
```

## 现有补丁

| 补丁 | 原因 |
| --- | --- |
| `passwall_packages/v2ray-plugin-use-golang1.27.patch` | v2ray-plugin 5.57.0 的 `go.mod` 要求 `go >= 1.26.11`，而 packages feed 默认的 `golang1.26` 是 1.26.9，且 OpenWrt 强制 `GOTOOLCHAIN=local` 不允许自动切换工具链，编译会立刻失败。把 `PKG_BUILD_DEPENDS` 指到 feed 自带的 `golang1.27`（1.27.1）即可，telegraf、tailscale 也是这么写的。等 packages feed 把 1.26 的补丁位升到 ≥1.26.11 后这条补丁可以去掉。 |
| `packages/xray-core-26.11.9-use-golang1.27.patch` | 把 xray-core 从 26.3.27 升到上游最新的 v26.11.9（2026-11-09）。该版本 `go.mod` 要求 `go 1.27`，所以同时把 `PKG_BUILD_DEPENDS` 改为 `golang1.27/host`。 |
| `packages/sing-box-1.14.6.patch` | 把 sing-box 从 1.13.21 升到上游最新的 v1.14.6（2026-11-28）。`go.mod` 只要求 `go 1.26.0`，沿用默认工具链即可，编译选项与 `sing-box`/`sing-box-tiny` 变体均未改动。 |

xray-core 与 sing-box 在 packages 和 passwall_packages 两个 feed 里都有配方，`./scripts/feeds install -a`
按 `feeds.conf.default` 中的顺序取先出现的 packages feed，因此这里升的是 packages 那份。passwall_packages
里对应版本相同（xray 26.11.9 / sing-box 1.14.6），但包名子集与 `CONFIG_SINGBOX_WITH_*` 一类配置符号不同
（它用 `CONFIG_SING_BOX_BUILD_*`，且没有 `sing-box-tiny`、`xray-example`），换用那份会改动现有 `.config`。
