# 板级配置与维护

## 构建配置

- Armbian 框架固定在 `config/armbian.commit`，沿用 FE SOM RK3399 的 `rockchip64` 内核家族。系统和镜像类型由 Actions 表单选择。默认的 `edge` 构建选用框架锁定的内核及 `config/armbian-cve.json` 所记录的安全补丁。
- 镜像采用 MBR 和从 16 MiB 开始的单个 ext4 分区。默认 `demo` 使用由 Demo 提供的 Rockchip 启动区，包含 DDR loader、U-Boot 和 Trust。实验性 `upstream` 使用 Armbian 为 FE SOM 构建的 U-Boot，配置为 `nanopc-t4-rk3399_defconfig`。 [Rockchip 启动布局](https://docs.u-boot.org/en/latest/board/rockchip/rockchip.html)
- 使用 extlinux 和独立的 SV-33A6X DTB。镜像和 BSP 包都带有指向同一份 extlinux 配置的板级启动脚本。根分区 UUID 由构建时生成并写入启动配置。
- 禁用 `/i2c@ff3d0000/fusb30x@22` 的 FUSB302 控制器。该节点在测试板上的 I²C 地址没有应答。信步《SV-33A64-B1 Series Motherboard User Guide》Ver1.1 的接口表列出 USB Type-A 和 USB 2.0 排针。该手册覆盖 SV-33A64-B1，SV-33A6X 的硬件以实物为准。 [设备树状态属性](https://devicetree-specification.readthedocs.io/en/latest/chapter2-devicetree-basics.html#status)
- 禁用 `/saradc@ff100000`（Rockchip SAR ADC）节点：原始 Demo DTB 缺少主线 Linux 驱动所需的 `vref-supply` 属性，导致探测失败（`-22`）。目前的无桌面服务器用途不需要模拟量采集，且 ADC 参考电压线路尚未核实，因此在构建阶段将其 `status` 设置为 `disabled`，保留原始 DTB 及其校验值。2026-12-06 实机手动修改 DTB 并重启后，SAR ADC 报错消失，CPU/GPU 温度仍可读取（约 51.1°C/52.2°C）；独立 TSADC 温度监测不受影响。未来需要模拟量采集时，应先核实实际参考电压及供电线路，补齐正确的 `vref-supply` 后再重新启用。
- 镜像使用 Armbian 的 RAM 日志。板级规则每分钟检查内核和系统文本日志，达到 4 MiB 后轮转，各保留两份压缩归档。其他 rsyslog 日志沿用发行版的轮转策略。

## 构建与验收

`build-info.txt` 记录项目和 Armbian 提交、所选系统与网络栈、各启动文件校验值和构建环境。`packages.tsv` 列出镜像内已安装的软件包。构建使用上游 OCI 缓存和 Actions 包缓存。在线 APT 仓库和运行器会更新，镜像可用同一配置重建，字节级结果会受这些输入影响。

更新框架或内核后，在备用 TF 卡上检查冷启动、热重启、以太网、Wi-Fi、IPv6、TUN 和存储，再将镜像用于日常部署。 [刷写与验证](testing.md)

## 系统更新

同一发行版内使用 APT 更新。升级内核和 BSP 前，可先通过 `apt list --upgradable` 核对变更。更新内核后检查 `/boot/Image`、`/boot/uInitrd` 和独立 DTB。U-Boot 更新涉及盘上启动区，应单独核对目标设备与引导版本。 [Armbian 更新说明](https://docs.armbian.com/getting-started/updating/)

构建和发布由手动工作流触发。启用发布时，默认分支上的成功构建会把镜像、校验文件、构建信息和包清单放到 Releases。实验性 `upstream` 镜像标为预发布。
