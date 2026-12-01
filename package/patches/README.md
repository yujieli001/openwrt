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
