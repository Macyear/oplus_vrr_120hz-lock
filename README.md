# Oplus VRR 120Hz Lock

> 面向 [ColorOS 17 移植到小米平板 6 (pipa)](https://github.com/Stefan-Atanasov/pipa-cos17-port) 的配套补丁：
> **锁定全局 120Hz 并在开机后自动生效**。
>
> 解决三个连在一起的问题：游戏被锁 60Hz、抬起手指几秒后掉回 60Hz、每次开机都得手动敲一次命令。

---

## 问题现象

在移植版 ColorOS 17 上跑第三方游戏时：

1. 游戏被限制在 **60Hz**，进游戏后画面明显不跟手；
2. 手指在屏幕上时是 120Hz，**抬起手指约 3~5 秒后掉回 60Hz**；
3. 手动执行 `service call oplusscreenmode 4 i32 1 i32 3` 可以临时拉到 120Hz，但**重启后失效**，而且抬手后照样掉回去。

三件事其实是同一条链路上的两个问题，本项目一次解决。

---

## 关联项目：pipa-cos17-port

本项目是 **[pipa-cos17-port](https://github.com/Stefan-Atanasov/pipa-cos17-port)**（Stefan-Atanasov 维护的
ColorOS 17 移植版）的用户侧补丁，**不是移植包的一部分**，两者可以共存。

移植包已经内置了本项目所需的一切前提：

| 移植包中的部分 | 与本项目的关系 |
| --- | --- |
| **SukiSU Nova**（内置 Root，`ksud` 3.0.0） | 本模块依赖它执行开机脚本，无需再装任何 Root 方案或第三方模块 |
| `module/tools/patch_vrr_config.py`（BUGS #11 的修复） | **同一份配置文件的镜像修改**：移植包让"空闲降频"恢复工作，本模块让"空闲降频"彻底关闭 |
| 步骤 `99-9r-auto-refresh-120.sh`（`refresh_rate_config.xml`） | 移植包把 Auto 模式默认刷新率设为 120；本模块**不碰这个文件**，作用在 touch-idle 策略与全局投票上 |
| 步骤 `99-c1-vrr-emit-events.sh`、`99-c3-vrr-content-gap.sh` | 同属 VRR 策略调优，方向不同，互不覆盖 |
| BUGS #62 游戏 FPS 解锁（伪装 Red Magic Nova 机型） | 让游戏**自己**提供高帧率选项；本模块是系统侧强制，二者互补 |
| Pipa Helper 里的 60/120 Hz 切换 | 面向系统与录屏的开关，不作用于第三方游戏的应用级限制 |

上游的 `patch_vrr_config.py` 注释里其实已经把机制写清楚了：

> ColorOS "touch idle" (OTI) lowers the rate 2.5 s after the last touch. It has two strategies:
> **SW lowers only the render rate (the panel stays at 120 Hz)**, HW switches the panel mode to 60 Hz.

并注明它自己的验证方式是 *bind mount + zygote restart* —— 与本项目观察到的"配置只在开机被解析一次"完全一致。

**不会覆盖移植包的改动**：模块在每次开机时都从本机当前的原厂配置**实时生成**修改后的副本，
所以即使以后移植包更新了 `patch_vrr_config.py`（或换了新的 donor 配置），移植包自己的修改依然会被保留。

---

## 根因分析

### 1. 掉帧不是应用请求的，是 ColorOS 主动压下来的

应用侧其实要的就是 120Hz：

    # dumpsys display
    PRIORITY_APP_REQUEST_BASE_MODE_REFRESH_RATE -> BaseModeRefreshRateVote{ mAppRequestBaseModeRefreshRate=120.00001 }
    PRIORITY_APP_REQUEST_RENDER_FRAME_RATE_RANGE -> RenderVote{ mMinRefreshRate=0.0, mMaxRefreshRate=120.00001 }
    mActiveModeId=1            # 面板本来就是 120Hz 模式

真正把渲染率压到 60 的是 ColorOS 的 touch-idle（OTI）策略：

    # dumpsys oplus_vrr_service
    TouchIdle switch: true hw: true sw: true adfr: true
    TouchIdleBean: TouchIdleBean{ mEnable=true, mHwEnable=true, mSwEnable=true,
                                   mTimeOut=3500, mLowestRate=60, ... }

`mTimeOut=3500` 对应"抬手 3.5 秒后降频"，`mLowestRate=60` 对应"降到 60Hz"，与实测完全吻合。

### 2. 投票命令压不住它

实测（`dumpsys SurfaceFlinger --timestats`）：

    手指按下      -> displayRefreshRate = 120 fps
    抬手 +4s      -> 120 fps
    抬手 +15s     -> 60 fps          # 掉下去了
    此时下发投票   -> 仍然 60 fps     # 投票救不回来

### 3. 运行时改配置不生效

    # dumpsys oplus_vrr_service
    ConfigSource = SYSTEM_CONFIG
      SystemSource = /my_product/etc/oplus_vrr_config.json
      DataSource = data/system/oplus_vrr_config.json

这个 JSON 由 system_server（`/system/framework/oplus-services.jar` -> `com.oplus.vrr.OPlusRefreshRateService`）
**开机时解析一次**。运行时 bind-mount 覆盖，解析早已结束，所以"只关 touch_idle"看不到任何效果。

### 4. `hw_lowest_rate` 在这个 ROM 里不存在

社区模块（如 Oneplus-LTPO-disable-unlock-fps-locking）会建议把 `hw_lowest_rate` 设成目标刷新率。
但本 ROM 的解析器并不读这个键 —— system_server 自己在日志里打印了它读的全部键名：

    E/VRR [OPlusOnlineConfigManager]: json 4 names: ["touch_idle","darkmode_enable","hw_enable","sw_enable",
        "mvt_enable","sw_whitelist_3rd","adfr_enable","timeout","content_threshold","content_gap_ms",
        "content_gap_loop_percent","ignore_emitevent","hw_nit_limit","hw_nit_limit_pwm","hist_data_enable",
        "hist_sampler_interval","hw_nit_lower_limit_light", ...]
    E/VRR [OPlusOnlineConfigManager]: json 9 names: ["touch_frame_change","strategy","frtc_capability",
        "whitelist","blacklist","min_framerate_map"]

没有 `hw_lowest_rate`，加了也不会被解析。这条路可以直接排除，不用再试。

---

## 解决方案

一个 KernelSU 模块，四个阶段动作：

| 阶段 | 脚本 | 动作 |
| --- | --- | --- |
| `post-fs-data` | `post-fs-data.sh` | 备份原厂配置 -> 从**实时原文件**生成修改后的副本 -> `mount --bind` 覆盖到 `/my_product/etc/oplus_vrr_config.json`。**赶在 system_server 解析之前** |
| `service` | `service.sh` | 循环重试 `service call oplusscreenmode 4 i32 1 i32 3`，直到真正返回成功（开机早期 binder 服务还没注册） |
| `boot-completed` | `boot-completed.sh` | 系统完全起来后再补一次投票 |
| 兜底 | `/data/adb/post-fs-data.d/`、`/data/adb/service.d/` | Magisk 风格通道，即使模块阶段脚本不触发也能完成同样的挂载与投票 |

被修改的配置项只有两处：

    "touch_idle": true          ->  "touch_idle": false
    "touch_frame_change": true  ->  "touch_frame_change": false

**全程不写入** `/my_product/etc/oplus_vrr_config.json` 本体，只做 bind-mount 覆盖，卸载即可无损还原。

---

## 安装

前提：已刷入 [pipa-cos17-port](https://github.com/Stefan-Atanasov/pipa-cos17-port)（内置 SukiSU Nova Root）。

**方式一：KernelSU / SukiSU 管理器**

模块 -> 安装 -> 选择 `oplus_vrr_120hz.zip` -> 重启。

**方式二：命令行**

    adb push oplus_vrr_120hz.zip /data/local/tmp/
    adb shell su -c "ksud module install /data/local/tmp/oplus_vrr_120hz.zip"
    adb reboot

> Windows 用户注意：脚本必须是 **LF 换行**，CRLF 会让 shebang 失效、开机脚本静默不执行。
> 本仓库提供的 zip 已经是 LF。

---

## 验证

    # 1. 各阶段执行日志
    adb shell su -c "cat /data/local/tmp/vrr_module.log"

    # 期望看到：
    #   === post-fs-data begin ===
    #   stock config backed up -> /data/local/tmp/oplus_vrr_config.original.json (9291 bytes)
    #   bind mount OK, "touch_idle":false,
    #   === service stage begin ===
    #   vote #11 OK -> Result: Parcel( 00000000 00000001 ... )
    #   === boot-completed begin ===

    # 2. bind-mount 是否生效
    adb shell su -c "mount | grep vrr"

    # 3. 配置内容
    adb shell su -c "grep touch_idle /my_product/etc/oplus_vrr_config.json"
    #   期望："touch_idle": false

    # 4. ColorOS 是否读到了新值
    adb shell su -c "dumpsys oplus_vrr_service | grep -o 'mEnable=false' | head -1"
    #   期望：mEnable=false

    # 5. 实际帧率（需要先进游戏）
    adb shell su -c "dumpsys SurfaceFlinger --timestats -enable"
    adb shell su -c "dumpsys SurfaceFlinger --timestats -dump -clear"
    #   期望：displayRefreshRate = 120 fps

---

## 实测数据

小米平板 6（pipa，1800x2880，144Hz LTPO），ColorOS 17 / Android 17 / 内核 4.19.325，
游戏为前台应用，注入触摸事件模拟"按下 -> 抬手"：

| 时刻 | 修复前 | 修复后 |
| --- | --- | --- |
| 完全不触摸 | 60 | **120** |
| 手指按下 | 120 | 120 |
| 抬手 +5s | 120 | **120** |
| 抬手 +12s | 60 / 120 混合 | **120** |
| 抬手 +20s | 60 | **120** |
| 抬手 +30s | — | **120** |

（修复前抬手 +15s 就已经掉到 60fps。）

---

## 卸载与回滚

**卸载模块**：SukiSU 管理器 -> 模块 -> 删除 -> 重启。模块的 `uninstall.sh` 会自动 `umount` 掉 bind-mount。

**只撤销 bind-mount，不卸载模块**：

    adb shell su -c "umount /my_product/etc/oplus_vrr_config.json"

原厂配置本体从未被修改，卸载后立即恢复出厂行为。

### 备份位置

模块每次开机都会把当前原厂配置备份一份：

| 路径 | 说明 |
| --- | --- |
| `/data/local/tmp/oplus_vrr_config.original.json` | 每次开机自动刷新（随 ROM 更新同步） |
| `/data/local/tmp/oplus_vrr_config.backup.json` | 静态备份 |
| `/data/local/tmp/vrr_backup_<时间戳>/` | 完整状态快照（配置 + dumpsys + getprop + mount） |

原厂文件大小应为 **9291 字节**（本移植包 v10 + donor C.09 实测值）。

---

## 文件说明

    oplus_vrr_120hz/
    |-- module.prop            模块元信息（id: oplus_vrr_120hz）
    |-- post-fs-data.sh        开机早期：备份 + 生成修改副本 + bind-mount 覆盖配置
    |-- service.sh             late_start 阶段：重试全局 120Hz 投票
    |-- boot-completed.sh      开机完成后：补一次投票
    |-- uninstall.sh           卸载时 umount bind-mount
    |-- watchdog.sh            可选看门狗，默认关闭（见下）
    |-- oplus_vrr_config.json  备用副本（实时生成失败时的兜底）

### 可选：投票看门狗

`touch_idle=false` 生效后通常不再需要。若某些场景仍被压回 60Hz，在模块目录创建一个空文件
`enable_watchdog`，`service` 阶段会启动 `watchdog.sh`，每 3 秒重放一次投票命令（更耗电）。

---

## 兼容性

| 环境 | 状态 |
| --- | --- |
| pipa-cos17-port v10 ~ v13（ColorOS 17 / Android 17） | 已验证 |
| SukiSU Nova / KernelSU-Next（`ksud` 3.0.0） | 已验证（模块脚本 + Magisk 风格 `script.d` 双通道） |
| 其他 ColorOS 17 机型 | 原理相同，但 `/my_product/etc/oplus_vrr_config.json` 的键名可能不同，脚本会检测 `touch_idle` 是否存在，不存在就跳过并写日志 |
| 纯净 ColorOS（有 SukiSU / KernelSU 即可） | 原理相同，同样可用 |

> 移植包在 `adb devices` 里显示的机型是 donor 的 `OPD2515`，设备代号仍是 `pipa`，属正常现象。

---

## 常见问题

**Q：日志里没有 post-fs-data 的记录？**
A：先确认模块已启用；再看脚本是不是 CRLF 换行。也可以手动触发：
`adb shell su -c "ksud post-fs-data"`。

**Q：`dumpsys` 里 `TouchIdle switch: true` 但 `mEnable=false`？**
A：正常。`TouchIdle switch` 是设备能力标记，真正的开关是 `TouchIdleBean.mEnable`。

**Q：为什么投票要在 service 和 boot-completed 各做一次？**
A：`service` 阶段跑得太早，`oplusscreenmode` 这个 binder 服务那时还没注册（会返回
`Service oplusscreenmode does not exist`）。脚本会一直重试直到成功，`boot-completed` 再兜一次底。

**Q：会不会更费电？**
A：会。全局锁 120Hz 且不再空闲降频，屏幕和 GPU 的功耗明显高于出厂行为。这是本项目的预期效果。

---

## 免责声明

本项目修改的是第三方系统组件的行为，可能导致功耗上升、屏幕老化加快以及个别应用异常。
请自行评估风险，**刷机前务必备份数据**。

模块不修改系统文件本体，仅做运行时挂载，可随时还原。

---

## License

GPL-2.0。与移植包内核仓库（`kernel_xiaomi_pipa_cos17`，GPL-2.0）保持一致。

模块内的 `oplus_vrr_config.json` 是从本机系统分区导出的 ColorOS 系统文件副本（仅作兜底），
其著作权归原厂所有；实际生效的配置是开机时从本机实时生成的。若要发布到公开仓库，
建议把该兜底副本从包中去掉（推导逻辑已内置，删除不影响功能）。

---

## 致谢

- [Stefan-Atanasov/pipa-cos17-port](https://github.com/Stefan-Atanasov/pipa-cos17-port) —— ColorOS 17 移植包与内核
- [Stefan-Atanasov/kernel_xiaomi_pipa_cos17](https://github.com/Stefan-Atanasov/kernel_xiaomi_pipa_cos17) —— 移植包内核
- SukiSU Nova / KernelSU —— Root 与模块框架
- 移植包维护者 `patch_vrr_config.py` 的分析，是定位 OTI 机制的直接线索

---

## English summary

KernelSU module that locks the display to 120 Hz on the
[ColorOS 17 port for Xiaomi Pad 6 (pipa)](https://github.com/Stefan-Atanasov/pipa-cos17-port)
and keeps it there across reboots.

ColorOS 17 forces third-party apps down to 60 Hz through its "touch idle" (OTI) policy
(`touch_idle` in `/my_product/etc/oplus_vrr_config.json`, `mTimeOut=3500`, `mLowestRate=60`).
The config is parsed by system_server **once at boot**, so editing it at runtime has no effect.
This module bind-mounts a patched copy in the `post-fs-data` stage (before system_server reads it)
and replays the global 120 Hz vote (`service call oplusscreenmode 4 i32 1 i32 3`) from the
`service` and `boot-completed` stages. The stock config is backed up on every boot and never
written to, so the change is fully reversible.

The port's own `patch_vrr_config.py` (BUGS #11) does the opposite: it restores idle downshift.
This module is its mirror image.
