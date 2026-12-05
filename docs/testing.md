# 刷卡、实机测试与恢复

首轮目标是从备用 TF 卡冷启动、接入以太网并完成 SSH 登录。保留当前可用的 TF 卡作为恢复介质。拔插前正常关机并断电。eMMC 上有既存引导数据，测试和恢复均使用 TF 卡。

## 刷写备用 TF 卡

1. 从 GitHub Releases 下载 `.img.xz`、`SHA256SUMS`、`build-info.txt` 和 `packages.tsv`，放在同一目录。先执行下列校验。
2. 用 Armbian Imager 的自定义镜像模式或支持该格式的镜像工具写入备用 TF 卡。工具若要求原始镜像，先用 `xz -dk 文件名.img.xz` 解压。选择目标时核对类型和容量，写入整个卡会覆盖其分区及数据。完成后启用工具的写入校验并安全弹出。
3. 接上有 DHCP 的有线内网，插入备用卡并上电。首次启动可能需要几分钟。查看路由器上的新租约，使用分配的 IP 登录。首次交互登录按 Armbian 默认流程用 `ssh -t root@新IP`，初始密码 `1234`，然后修改密码并建立普通用户。也可在刷写时通过 Armbian Imager 设置首次登录和 SSH 公钥。 [Armbian 首次启动](https://docs.armbian.com/getting-started/first-boot-and-login/) · [首次启动预置](https://docs.armbian.com/user-guide/autoconfig/)

```bash
sha256sum -c SHA256SUMS
xz -t -- *.img.xz
```

## 验收

登录后记录 Actions 运行号、镜像 SHA256、测试卡、内核版本、设备树型号与实际根分区。根分区应位于备用 TF 卡，设备树应显示 `SV-33A6X`。

```bash
cat /etc/os-release
uname -m -r
dpkg --print-architecture
tr -d '\000' < /proc/device-tree/model; echo
findmnt -no SOURCE,FSTYPE /
lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS
for d in /sys/block/mmcblk[0-9]/device/type; do
    printf '%s ' "$d"
    cat "$d"
done
ip -br link
ip -br addr
ip -6 route
sudo modprobe tun
test -c /dev/net/tun
sudo journalctl -b -k -p warning
systemctl --failed
```

- 确认链路、DHCP 和 IPv6，并从另一台内网设备持续访问 SSH。路由器需提供 IPv6 才能检验全局 IPv6 连通性。
- 对有代表性的 EasyTier 配置，用已有节点做一个连通测试。先确认 TUN 设备正常，再验证节点路由和实际流量。
- 检查内核日志中的 MMC 超时、CRC 和 I/O 报错。需要核对 eMMC 读取时，在 `lsblk` 与设备类型确认编号后做小范围只读读取。eMMC 安装及持续写入性能另行验收。
- 确认板级 DTB 中 SAR ADC 已禁用，内核日志不再出现 SAR ADC 探测失败；读取 `/sys/class/thermal/thermal_zone*/type` 和对应的 `temp`，确认 CPU、GPU 温度监测仍正常。该调整已在测试板上手动修改 DTB 并热重启验证，新构建镜像仍需执行同样的验收。
- 使用独立 DC 电源，记录空载和常用负载下的日志空间与网络连通性。使用 NetworkManager 的镜像可用 `nmtui` 配置 Wi-Fi。
- 分别测试一次正常热重启和至少两次完全断电后的冷启动。新卡可连续运行一段时间后，再考虑替换现有在线系统。

## 恢复

- 首次启动无 SSH 时，检查交换机端口链路、路由器新租约和已知可用的网线。若 IP 重用导致 SSH 主机密钥变化，确认当前确实是新卡后，再更新客户端对应记录。
- 超过合理启动时间且无法登录时，断电换回原卡，再开机检查旧系统。记录候选卡的 SHA256、时间、链路与租约状态。误刷备用卡时，用已保存的完整镜像重新写卡即可。
- 若以后要试验 eMMC，先在独立介质上验证能冷启动的恢复系统，并离线保留 eMMC 全盘备份及哈希。eMMC 写入及 Rockchip MaskROM 恢复涉及板型和硬件操作，需单独确认实际接法与已验证工具，再安排写入。
