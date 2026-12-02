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
| `openrung/10-client-default-passwall2-direct-group.patch` | openrung 缺省配置改为联动 `passwall2`（上游缺省是 `passwall`）。另外：passwall2 开 `localhost_proxy` 时会劫持本机流量，而本固件缺省把 passwall2 分流默认出口指向 openrung 的本机 socks（127.0.0.1:44025），节点自身引导流量会被送进 sing-box 形成自引用死锁。这里补一个 uci-defaults（建 `passwall_direct`/gid 9912 组、把 `openrung.org` 固定到 223.5.5.5 直解、使能并启动服务），并让 procd 实例主组设为 9912，命中 passwall2 自维护的 PSW2_DIRECT 豁免（该豁免是 nat_output/mangle_output 第一条规则，DNS/TCP/UDP 全覆盖）。 |
| `openrung/20-client-download-prebuilt-bin.patch` | 上游仓库只是打包配方，`Build/Prepare` 引用的 `./files/openrung-client.bin` 与 `$(TOPDIR)` 下的许可证文件在 feed 检出里都不存在，原样编译必失败。客户端是静态链接的 Go/sing-box 二进制（与固件用户空间无关），改为按 `$(ARCH)` 从上游 GitHub Release 下载对应 IPK/APK 资产（带 SHA256），apk 用主机端 `apk extract` 解包、ipk 用 tar 解 `data.tar.gz`，取其中的 `openrung-client.bin`；许可证文件改从 feed 根目录取。 |
| `openrung/30-luci-app-fix-license-path-and-depends.patch` | 同上，`luci-app-openrung` 的 `$(TOPDIR)/LICENSE` 路径在 feed 场景不存在，改从 feed 根目录拷进 build 目录；DEPENDS 补 `+luci-lua-runtime`（本树 LuCI 的 Lua/CBI 运行时已独立成包，只有 luci-base 不会被 dispatcher 加载）。 |
| `passwall2/10-default-openrung-socks-node.patch` | passwall2 首启缺省配置（`0_default_config`）里增加 openrung 的 socks 类型节点（127.0.0.1:44025，无认证 socks5），并把分流节点 `rulenode` 的 `default_node` 从示例节点 `examplenode` 换成 `openrung`，与测试路由器上的实机配置保持一致。防死锁依赖上一行的 DIRECT 组方案。 |
| `passwall2/20-menu-title-passwall2.patch` | LuCI 菜单标题由上游的 `PassWall 2`（带空格的品牌名写法）改为 `PassWall2`（与包名/仓库名一致的连写）。全界面仅此一处，zh-cn.po 无该词条、不存在翻译覆盖。 |
| `openrung/40-luci-app-passwall2-labels.patch` | openrung LuCI 页面上 `passwall_service` 下拉项的显示文案：选项 `PassWall 2` 改为 `PassWall2`，说明改为"本固件缺省配置为 passwall2"；下拉缺省值也从 `passwall` 改为 `passwall2`，与 `10-…` 改后的 UCI 缺省一致（原来页面上选项默认高亮 passwall、实际 UCI 是 passwall2，两者对不上）。 |

## openrung feed 的升级方式

`feeds.conf.default` 里 openrung 按 commit 钉住（`^dece25d…`）。升级客户端版本时：
上游 [Releases](https://github.com/mengxianbo/openwrt-openrung/releases/latest) 换 tag 后，
改 `20-…prebuilt-bin.patch` 里的 `PKG_VERSION`、各架构资产名与 SHA256（对照
`SHA256SUMS`），再更新钉住的 commit 并 `./scripts/feeds update openrung`。
映射表已覆盖 x86_64 / aarch64 / 常见 armv7 的 OpenWrt `$(ARCH)` 名；映射不到的
架构编译时会报"没有对应的上游预编译产物"，此时按注释补一行即可。

xray-core 与 sing-box 在 packages 和 passwall_packages 两个 feed 里都有配方，`./scripts/feeds install -a`
按 `feeds.conf.default` 中的顺序取先出现的 packages feed，因此这里升的是 packages 那份。passwall_packages
里对应版本相同（xray 26.11.9 / sing-box 1.14.6），但包名子集与 `CONFIG_SINGBOX_WITH_*` 一类配置符号不同
（它用 `CONFIG_SING_BOX_BUILD_*`，且没有 `sing-box-tiny`、`xray-example`），换用那份会改动现有 `.config`。
