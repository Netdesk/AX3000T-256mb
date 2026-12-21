# AX3000T V1（MT7981B）+ F50L2G41LB 256MiB ImmortalWrt 编译套件

目标：编出能识别并把 256MiB（2×1024×128KiB，双 die）用满的 ImmortalWrt，走 **ubootmod / OpenWrt U-Boot 布局**（无 NMBM）。

## 为什么给你套件而不是我直接编
当前执行环境只有 **2 核 / 3GB 内存 / 9.7GB 磁盘**，ImmortalWrt 单 target 编译需要 ≥28GB 磁盘和数小时 CPU 时间，在这里必然在 `toolchain` 阶段磁盘写满失败。所以补丁已经在你机器上**逐文件核对并通过 `git apply` 校验**，编译交给 GitHub Actions（你原本的方案）。

## 一、GitHub Actions（推荐）

### A. 一条命令（有电脑时最快）
```bash
chmod +x push.sh && ./push.sh     # REPO=my-repo 可改仓库名
```
`gh` 首次会走浏览器授权（不接触你的密码）。推送即触发编译；`gh run watch` 看进度，
`gh run download -n immortalwrt-ax3000t-256m -D ./firmware` 取产物。

### B. 网页手工（不用装任何工具）
> GitHub 网页的 **Upload files 会静默丢弃以点开头的文件/文件夹**（显示 "This file is hidden."），
> 所以 `.github/` 永远传不上去。套件已把补丁挪到可见的 `ci/`，只剩 `.github/workflows/` 需要手建。

1. 新建空仓库（Public，**不勾** README/.gitignore）。
2. **Add file → Upload files**，拖入：`ci/`、`seeds/`、`README.md`、`build-local.sh`、`push.sh` → Commit。
3. **Add file → Create new file**，文件名处直接粘贴下面这一整行（斜杠会自动建目录）：
   ```
   .github/workflows/build-ax3000t-256m.yml
   ```
   然后把 `.github/workflows/build-ax3000t-256m.yml` 的内容整段贴进编辑区 → Commit。
   这一次 commit 就会自动触发首次编译（workflow 有 push 触发）。
4. 若没自动跑：**Actions** → 左侧 **Build ImmortalWrt for AX3000T (256MiB NAND)** → **Run workflow**。
5. 约 70–120 分钟，在该次 run 底部下载 artifact `immortalwrt-ax3000t-256m`。

### C. 想连点都不用点（github.dev）
在仓库页按键盘 **`.`**（句点）→ 打开网页版 VS Code → 把整个套件文件夹（含 `.github`）拖进左侧文件树 → 左侧 Git 面板 Commit & Push。此法同样能处理点开头的目录。


产物（`bin/targets/mediatek/filogic/`）：

| 文件 | 用途 |
|---|---|
| `...ax3000t-ubootmod-preloader.bin` | BL2，写芯片 `0x0`（1MiB） |
| `...ax3000t-ubootmod-bl31-uboot.fip` | FIP（BL31+U-Boot），写芯片 `0x380000`（2MiB） |
| `...ax3000t-ubootmod-initramfs-recovery.itb` | TFTP 恢复镜像，用于首次装机 |
| `...ax3000t-ubootmod-squashfs-sysupgrade.itb` | 正式固件（`IMAGES := sysupgrade.itb`，无 factory.bin） |

## 二、本地 Linux 编译
```bash
chmod +x build-local.sh
./build-local.sh          # SRC_DIR=/path/to/immortalwrt 可指定已有源码
```
脚本自带磁盘检查、补丁幂等应用（已应用则跳过）、feeds、配置、下载、编译、校验和。

## 三、补丁改了什么（4 个文件）
1. `target/linux/mediatek/dts/mt7981b-xiaomi-mi-router-ax3000t-ubootmod.dts`
   - `ubi`：`0x600000 + 0x7000000` → `0x600000 + 0xf000000`（240MiB）
   - `/delete-node/ partition@7600000;` + 新增 `KF`：`0xf600000 + 0x40000`（尾部留 9.75MiB）
2. `package/boot/uboot-mediatek/patches/440-add-xiaomi_mi-router-ax3000t.patch`
   - U-Boot 自己的板级分区表同步改成同样两个区间（否则 U-Boot 里 `ubi` 只有 112MiB）
3. **新增** `package/boot/uboot-mediatek/patches/113-mtd-spinand-esmt-add-support-for-F50L2G41LB.patch`
   - U-Boot `esmt.c`：新增 `F50L2G41LB`（ID `0x0a`，`ntargets=2`）+ `0xc2` 的 `select_target`
   - 基线是 **U-Boot v2026.07 + 已有 102 号补丁**（102 引入了 `esmt_8c_spinand_table`），已实测 `patch -p1` 无 fuzz 通过
4. **新增** `target/linux/mediatek/patches-6.18/332-mtd-spinand-esmt-add-support-for-F50L2G41LB.patch`
   - Linux 6.18 `esmt.c` 同款条目，执行函数用 `spinand->spimem`，已对 `linux v6.18` 原文件实测通过

关键约束：双 die 芯片 `ntargets > 1` 时两者都必须实现 `->select_target()`，否则 probe 直接报
`SPI NANDs with more than one die must implement ->select_target()` 并 `-EINVAL`，表现为「找不到 flash」。

## 四、刷写顺序（换好芯片之后）
1. **编程器**（CH341A / 免拆夹）写空片：`preloader.bin` → `0x0`；`bl31-uboot.fip` → `0x380000`。
2. 上电，网线接 LAN，PC 设 `192.168.1.254`，起 TFTP（放 `...initramfs-recovery.itb`）。
3. U-Boot 启动时按住 reset 键（`boot_first`）→ 走 `boot_tftp_recovery`，进恢复系统。
4. 恢复系统里 `sysupgrade -n ...squashfs-sysupgrade.itb`，或直接重启进 bootmenu 选
   `4`（TFTP 载入正式固件并写入 NAND）。
   已有可用 U-Boot 时也可用 bootmenu `6`/`7` 通过 TFTP 回写 FIP / BL2，不必拆片。

## 五、首次上电必须确认的三行
```
SPI NAND was found.            <- 256 MiB, block size: 128 KiB   ← 若只报 128 MiB，esmt 条目没生效
0x000000000600000-0x0000000f600000 : "ubi"      (0x600000 起，0xf600000 止 → 240MiB)
UBI: available PEBs: 1912~1920
```
`available PEBs × 128KiB ≈ 240MiB` 才算真正用满；如果 U-Boot 里 `ubi` 仍是 112MiB，说明 440 补丁那一处没改到。

## 六、坑位提醒
- 不要拿这个固件往 128MiB 原片机器上刷（uci 布局对不上，写坏 UBI）。
- 不要混用 bl-mt798x 的 U-Boot（那套默认开 NMBM，`nmbm0` 只有 248MiB），内核 DTS 与 U-Boot 必须同一套布局。
- `UBINIZE_OPTS := -E 5`、`BLOCKSIZE 128k`、`PAGESIZE 2048` 与原厂一致，不需要改。
- 换片后 MAC/EEPROM 在 `0x180000` 的 `factory` 分区，编程器只写 BL2+FIP 时该区域为空 → 首次进恢复系统后需从旧片备份回写 `factory`（或用 `macaddr` 手动设置）。
