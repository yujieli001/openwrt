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
| `packages/sing-box-1.14.7.patch` | 把 sing-box 从 1.13.21 升到上游最新的 v1.14.7（2026-12-01，12-03 更新；前一版 1.14.6 补丁已被本补丁取代）。`go.mod` 只要求 `go 1.26.0`，沿用默认工具链即可，编译选项与 `sing-box`/`sing-box-tiny` 变体均未改动。 |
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
里版本为 xray 26.11.9（相同）/ sing-box 1.14.6（落后我们一份），但包名子集与 `CONFIG_SINGBOX_WITH_*` 一类配置符号不同
（它用 `CONFIG_SING_BOX_BUILD_*`，且没有 `sing-box-tiny`、`xray-example`），换用那份会改动现有 `.config`。

## 改 `target/linux/**/image/*.mk` 的 `DEVICE_PACKAGES` 后必须让包元数据失效

`target/linux/x86/image/64.mk` 的 `Device/generic` 已恢复成与上游 v25.12.6 逐字节一致（本地提交
`ddb3fac773` 曾把它精简成 `kmod-e1000e kmod-igb kmod-macvlan`），这行就是驱动清单的唯一来源，
`.config` 里不需要任何手工条目（`kmod-macvlan` 除外，它不在上游列表里，仍靠
`CONFIG_PACKAGE_kmod-macvlan=y` 带入）。

通路：`DEVICE_PACKAGES` → `scripts/target-metadata.pl` 写 `select DEFAULT_<pkg>` 进
`tmp/.config-target.in` → `scripts/package-metadata.pl` 给每个包写 `default y if DEFAULT_<pkg>`
进 `tmp/.config-package.in` → `CONFIG_PACKAGE_<pkg>=y` → 装进 rootfs。

坑在于 `tmp/.config-package.in` 与 `tmp/.packageinfo` 是**缓存**，改完 `.mk` 后单跑一次
`make defconfig` 可能仍用旧的元数据，表现是 `.config` 里只多了 `CONFIG_DEFAULT_kmod-*=y`
这类标记、`CONFIG_PACKAGE_kmod-*` 一个没加，构建照样 exit 0、只是镜像里没有那些驱动 ——
很容易误判成"这行的作用机制坏了"。（grep 找 `CONFIG_DEFAULT_` 也搜不到消费点，因为 kconfig
在生成的 `.in` 里去掉了 `CONFIG_` 前缀。）

正确做法与验证（均已实测）：

```sh
rm -f tmp/.config-package.in tmp/.packageinfo
make defconfig
for k in amazon-ena amd-xgbe bnx2 dwmac-intel e1000 e1000e forcedeth fs-vfat \
         igb igc ixgbe r8169 tg3 drm-i915; do
	grep -q "^CONFIG_PACKAGE_kmod-$k=y$" .config || echo "缺 kmod-$k"
done
make -j$(nproc)
grep '^kmod-' bin/targets/x86/64/openwrt-x86-64-generic.manifest	# 逐个核对
```

`CONFIG_TARGET_PER_DEVICE_ROOTFS` 在本树开不了：它 `depends on TARGET_MULTI_PROFILE`（未开），
写进 `.config` 会被 kconfig 静默丢弃。本树单 profile，也不需要它。
