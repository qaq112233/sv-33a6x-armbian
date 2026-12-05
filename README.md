# SV-33A6X Armbian 固件

面向信步 SV-33A6X（RK3399）的 ARM64 无桌面镜像。默认使用 **Ubuntu 26.04 LTS Server**、**Demo U-Boot** 和 **NetworkManager**。

## 下载与首次登录

从 [GitHub Releases](https://github.com/qaq112233/sv-33a6x-armbian/releases) 下载 `.img.xz` 和 `SHA256SUMS`。在下载目录用 `sha256sum -c SHA256SUMS --ignore-missing` 核对镜像，再使用 Armbian Imager 等工具写入 TF 卡。

全新镜像默认账号为 `root`，初始密码为 **`1234`**。首次 SSH 登录会引导修改密码和创建普通用户。Server 版可通过 `sudo nmtui` 配置 Wi-Fi。 [Armbian 首次登录](https://docs.armbian.com/getting-started/first-boot-and-login/) · [刷写与验证](docs/testing.md)

## 自行构建

在 **Actions → Build SV-33A6X firmware → Run workflow** 选择参数。可以在自己的 fork 中运行。

| 参数 | 可选值 | 默认值 |
| --- | --- | --- |
| 系统 | Ubuntu 26.04 LTS (resolute)、Debian 13 (trixie) | Ubuntu 26.04 LTS (resolute) |
| 镜像类型 | `server`、`minimal` | `server` |
| 网络栈 | `auto`、`network-manager`、`systemd-networkd` | `auto` |
| 内核分支 | `edge`、`current` | `edge` |
| 内核版本 | 留空使用框架默认值，或填写同系列版本 | 留空 |
| 启动配置 | `demo`、`upstream`（实验性） | `demo` |
| 仅用缓存内核 | `true`、`false` | `false` |
| 发布到 Releases | `true`、`false` | `true` |

网络栈为 `auto` 时，Server 使用 NetworkManager，Minimal 使用 systemd-networkd。Minimal 也可以显式选用 NetworkManager。构建会校验镜像中的网络栈和包清单。发布步骤在默认分支上执行，实验性 `upstream` 镜像标为预发布。 [Armbian Build One by One](https://github.com/armbian/os/blob/main/.github/workflows/complete-artifact-one-by-one.yml)

## 板级配置

使用 SV-33A6X 专用设备树和 extlinux 启动。手册列出的接口为 USB Type-A 与 USB 2.0 排针，板上 FUSB302 节点无 I²C 应答，因此在设备树中禁用该节点。原始 DTB 的 SAR ADC 缺少参考电压供电描述，暂时禁用该节点，不影响温度监测。镜像面向独立 DC 供电环境。 [板级配置与维护](docs/maintenance.md)

日常软件包在同一发行版内通过 APT 升级。引导程序、板级设备树和预装配置变更通过新镜像发布。

感谢 **Demo** 提供 SV-33A6X 适配镜像、板级设备树和启动区。构建脚本采用 GPL-2.0-only。 [启动资产来源](boot-assets/README.md)
