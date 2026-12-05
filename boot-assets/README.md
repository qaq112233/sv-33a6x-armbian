# SV-33A6X 启动资产

感谢 **Demo** 提供 SV-33A6X 板级适配。

- `rk3399-sv-33a6x.dtb` 是 Demo 提供的板级 DTB，构建会从中生成镜像使用的设备树。
- `demo-boot.bin.xz` 取自 Demo 提供的 `Armbian-unofficial_26.05.0-trunk_SV-33A6X-rk3399_noble_edge_7.0.0-rc7.img`，覆盖磁盘 32 KiB 到 16 MiB 之前的启动区。该区域包含 Rockchip DDR loader、Trust 和 U-Boot `2017.09-04112-gb8e0774-dirty`。

`config/demo-sha256.json` 锁定 DTB 和三个引导区校验值。分发时保留上游组件的版权和许可。 [U-Boot 许可](https://docs.u-boot.org/en/latest/develop/licenses.html) · [Rockchip rkbin 许可](https://github.com/rockchip-linux/rkbin/blob/master/LICENSE)
