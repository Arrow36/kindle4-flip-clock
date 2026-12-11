# kfc（Kindle Flip Clock）

[English](README_EN.md) · 专为 Kindle 4 Non-Touch（K4NT）制作的 KUAL 全屏翻页时钟。

**当前版本：2.6.7** · [下载最新版](https://github.com/Arrow36/kindle4-flip-clock/releases/latest) · [更新记录](CHANGELOG.md)

![kfc 预览](docs/preview.svg)

它把闲置的 Kindle 4 变成一块墨水屏时钟：显示时间、公历日期、星期、农历和电量，并可通过实体按键直接切换方向、12/24 小时制和浅深色主题。

> 当前版本采用“翻页钟外观 + 数字卡片缓存 + 下一分钟变化区域预生成”。普通分钟只更新发生变化的一至两个数字，不生成完整 PNG，也没有中间过渡帧。

## 2.6.7 的主要修改（8.90 天完整周期遥测驱动：根除 `lead=3` 漂移震荡、`rtc_late` 零 Wi-Fi 实时前馈、零临时文件管道 IPC 与 `wifid` 假死自救）

基于 v2.6.6 连续运行 **213.70 小时（8.90 天，`100% / 4160mV -> 1% / 3427mV`，均耗 `0.463%/h`，CPU 唤醒 `5.36%` / 深度休眠 `94.64%`，`12,609` 次局刷 `100%` 命中，`:59:59` 误杀 `0` 次，`< 60s` 时间准确度 `98.57%`）** 的完整周期遥测（`kfc.log`，15,539 行），针对走时极值偏差、常规分钟唤醒大头（占总唤醒 `90.5%`）与 Wi-Fi 超时占比（占射频 `57.5%`）进行了 5 项精准优化：

1. **移除 `EFFECTIVE_PPM < -3000` 强制 `lead=3` 引发的闭环震荡与空等 Bug（`wait_for_event_or_minute`）**
   - **修改理由**：9 天日志中 `EFFECTIVE_PPM < -3000` 共触发 6 个区间（`12.8h`），100% 出现双重副作用——提前 3s 醒来但刷新门槛仍为 2s 导致每分钟白白空转 `+0.9s`（`3.49s/min` vs `3.00s/min`），同时改变 `echo mem` 子秒相位引发 `+2500 PPM` 跳变，制造跨 `-3000 PPM` 阈值的持续乒乓震荡。
   - **技术实现**：统一使用 `RTC_WAKE_LEAD_SECONDS`（`2s`）唤醒（实测 `lead=2` 下 612 次 `forward 1s` 分钟切屏中位数仅 `+120ms`），彻底消除乒乓震荡并省电。
2. **基于 `rtc_late` 的实时漂移前馈与模态跳变检测（`record_rtc_resume_lateness`）**
   - **修改理由**：9 天数据揭示剔除 `lead=3` 后硬件漂移与区间平均 `rtc_late` 呈强线性相关（`r = +0.8969`，81 组样本），所谓 `±5000 PPM` 双峰跳变本质是 `mxc_rtc` 整秒相位锁定，在 SNTP 运行前几小时就能通过 `rtc_late` 实时观测到。
   - **技术实现**：每次正常唤醒以整数 EWMA（`1/16`）平滑跟踪 `rtc_late`，当相对基准偏移 `≥ 200ms`（且满 10 样本）时按 `K = 8500 PPM/s` 叠加实时前馈（限幅 `±6000 PPM`），偏移 `≥ 300ms` 同步触发 `streak=0` 提前重校，并在下次 SNTP 时将已施加的前馈均值无损吸收进 `ADAPTIVE_PPM_TRIM`（9 天离线回放将最大误差由 `85.7s` 压至 `43.6s`、`< 60s` 准确度升至 `100%`，零额外 Wi-Fi 耗电）。
3. **双工管道零临时文件 IPC 与热路径去 Fork（`render_server.lua`、`start.sh`）**
   - **技术实现**：`RENDER_REPLY_FIFO`（`fd 9`）就绪时直接传 `STATUS_PATH="-"`，由 `render_server.lua` 将单行回复直接写回管道，每 9 天砍掉约 5 万次 `/tmp/kfc/render-status-*` 文件创建/重命名/删除与 10 万次 `rm` 进程 fork；同步用零 fork 的 `format_cs_into` / `compute_effective_ppm` 替换子 shell，将 `sleep_until_monotonic_centiseconds` 简化为单次 `usleep`，并在后台子进程关闭 `fd 8/9`。
4. **保守优化局刷默认稳定时间至 `600ms`（配置自动迁移至 v11）**
   - **技术实现**：将默认 `PARTIAL_REFRESH_DURATION_MS` 由 `800ms` 调整为 `600ms`（含 `200ms` 电荷泵余量共 `800ms` 稳定等待；自动迁移旧版默认值 `800 -> 600` 并保留自定义值，启动首行新增 `partial_ms=...`），每分钟净省 `~0.20s` 唤醒并使切屏更贴近 `:00.00`。
5. **Wi-Fi 超时 `cmState` 诊断与 12s `wifid` 假死自救（`time_sync.sh`）**
   - **技术实现**：超时日志附带 `cmState=...` 便于定位断网根因；因 `85.1%` 正常连接在 `6–11s` 完成，若在 `WAITED=12s` 时 `cmState` 仍滞留 `NA`/`READY`/空值，则主动执行一次 `wifi_nudge_connection`（`enable 1` + `ensureConnection wifi`）唤醒假死状态，且不打断正在关联的 `PENDING`。

## 2.6.6 的主要修改（9.13 天实测续航新纪录、修复 `:59:59` 提前完赛对时误杀与放宽二波 Wi-Fi 超时至 26s）

基于 v2.6.5 从多看热切（`Exit 4`）直接启动后连续运行 **219.20 小时（9.13 天，100% / 4147mV -> 2% / 3450mV，平均每小时仅耗电 0.447%，CPU 唤醒占空比低至 5.22% / 深度休眠 94.78%，12,929 个普通分钟局刷命中率 99.985%）** 的完整放电周期遥测（`kfc.log`，16,038 行），修复全刷提速后暴露出的两项走时精度细节：

1. **修复整点全刷提前完赛引发的 `:59:59` 自动对时秒杀（`auto_sync_past_minute_deadline`）**
   - **修改理由**：v2.6.5 将整点 PNG 全刷提速至 `180–190ms` 后，提前 `700ms` 触发的整点重绘经常在 `XX:59:59.52`（整点前约半秒）提前收工并拉起后台对时；旧版 `wait_for_wifi()` 用 `$(date +%s) % 60 >= 38` 判断分钟截止线，把整点前的 `:59` 秒误判为整点后的第 59 秒，刚开 Wi-Fi 便当场掐断并触发阶梯退避（9.13 天内误杀 24 次，造成最长 39 小时脱网盲跑）。
   - **技术实现**：在 `time_sync.sh` 中新增 `auto_sync_past_minute_deadline()`，改为按相对本次整点 `CURRENT_FRAME_EPOCH` 的真实秒数（`NOW - CURRENT_FRAME_EPOCH`）判定 `+38s` / `+40s` 截止线（无 `CURRENT_FRAME_EPOCH` 时增加 `< 55` 兜底），彻底根除提前半秒启动导致的误杀与无效开射频耗电。
2. **放宽默认 Wi-Fi 连接超时至 `26s`（配置版本自动迁移至 v10）**
   - **修改理由**：53 次成功连网耗时统计呈明显双峰——首波握手集中在 `6–11s`（45 次），二波重连集中在 `16–19s`（7 次），紧贴旧默认值 `20s` 被截断。
   - **技术实现**：将默认 `TIME_SYNC_TIMEOUT` 从 `20s` 调整至 **`26s`**（仍早于 `:00:38` 下一分钟保护线 12 秒，且自动迁移旧版默认 `20s` 配置并保留用户自定义值），救回边缘二波握手，使全天候走时稳定锁在 `±15s`（分钟显示零误差）内。

## 2.6.5 的主要修改（彻底根治多看热切 3 倍降速与 `browserd` 句柄泄漏、3 秒极速清理与稳态防振荡收敛）

基于同机“原生冷启 vs 多看热切（`Exit 4`）”全系统 A/B 对照取证，锁定并根除了多看热切后残留至今的全刷 3 倍变慢（`600ms -> 190ms`）、高频 FUSE 唤醒（`4.87s/min -> 2.52s/min`）与 `eink_fb_hal` 句柄泄漏，实机热切表现已全面恢复至原生冷启最优水平：

1. **进程入口环境变量与工作目录净化（`sanitize_process_environment`）**
   - **修改理由**：冷热启动 `env` 对照捕获到多看热切后 `framework -> KUAL` 遗留了 `LD_LIBRARY_PATH=.:/DuoKan/lib/:../lib/:`、`FONTCONFIG_PATH=/DuoKan/res/fontconfig`、`LD_PRELOAD=/usr/java/lib/libmicrowindowsawt.so` 及 `/mnt/us/extensions/kfc` 工作目录。每次执行 `eips`、`date`、`lipc-get-prop` 等外部命令都会强行预加载 Java AWT 库并穿透 `/mnt/us` FUSE 服务（`fsp`）搜索当前目录，导致每次 `exec` 多卡 ~200ms、启动期 `fsp` CPU 暴涨 11 倍（`18.16s` vs `1.66s`）、`wait_for_wifi` 20 秒超时拖成 30–34 秒。
   - **技术实现**：`main()` 启动即调用 `sanitize_process_environment()` 清除 `LD_LIBRARY_PATH` / `LD_PRELOAD` / `FONTCONFIG_PATH`、重置纯净 `PATH` 并 `cd /tmp` 脱离 FUSE 挂载点。热切实测首帧全刷从 **`600ms` 降至 `190ms`**，切屏偏差从 `+350..+1250ms` 回到 **`-350..+20ms`**，单分唤醒从 `4.87s` 砍半至 **`2.52s`（占空比 4.2%）**，`fsp` 启动耗时骤降 **85%**（`2.79s`）。
2. **清理残留 `browserd`（`eink_fb_hal` 引用 `4 -> 3`）与 3 秒极速启动净化**
   - **修改理由**：全系统进程与 `lsmod` 差分显示 `pmond` 管理的 `/usr/bin/browserd`（`state=T`, 7 线程）在停掉框架后仍占用 `/dev/fb0`（`eink_fb_hal` 引用计数为 `4`，原生为 `3`）；同时 v2.6.4 的 148 次 `/proc/*/cmdline` `tr` 子进程在热切下耗时 37 秒。
   - **技术实现**：通过 `/etc/init.d/browserd stop` + `pmond stop browserd` + `killall -9` 清理 `browserd`（实测 `eink_fb_hal` 引用立即降回 **`3`**）；将清理改为单条多参数 `killall -9`（补充 `S96rundk`、`usbsingle.sh` 等多看脚本）与单次 `ps | awk` 扫描，清理耗时由 **37 秒缩至 3 秒**（-92%），并将详细诊断快照收敛至 `DEBUG_LOG=1` 按需开启。
3. **稳态晶振校准防振荡与 2 小时巡航保持（`update_adaptive_drift_trim`）**
   - **技术实现**：将稳态收敛判定线从 `800 PPM` 微调至 **`1000 PPM`**（保留 `10s` 偏移上限与 `15s` 熔断保护），并将小残差区（`|DRIFT_PPM| < 1500`）步长阻尼从 `1/2` 平滑为 **`1/3`**，避免单小时 `date +%s` 整秒量化噪声在 ~880 PPM 边缘来回过冲并频繁重置 `DRIFT_CONVERGED_STREAK`。

## 2.6.4 的主要修改（解除 KUAL `nice=5` 优先级限制、修复回复管道令牌错位与深度清理多看脚本残留）

基于 v2.6.3 16 小时实测日志与多看 `DIAGNOSTIC.log` 交叉取证，根治多看“切换到原系统”（`Exit 4`）热切后出现的刷屏慢 4 倍（`80ms`）、切屏晚 1 秒（`+950ms`）及高耗电（`1.54%/h`）三项底层问题：

1. **启动立即恢复 `nice=0` 调度优先级（`restore_normal_priority`）并关闭 `ignore_nice_load`**
   - **修改理由**：KUAL Kindlet 启动的脚本与子进程默认带有 `nice=5` 低优先级枷锁（Linux CFS 权重仅 335 vs 普通进程 1024），一旦遭遇后台竞争会被剥夺 75.3% CPU 时间片（正好变慢 4.057 倍），且内核 `ondemand` 的 `ignore_nice_load=1` 会忽略其升频请求。
   - **技术实现**：`main()` 入口及净化函数立即将主脚本与 `render_server.lua` 重置为 `nice=0`，并将 `ondemand/ignore_nice_load` 设为 `0`、恢复 `scaling_max_freq`。

2. **修复 `wait_renderer_reply()` 回复管道（`fd 9`）令牌错位导致 `WAIT_UNTIL` 跌入 1 秒轮询**
   - **修改理由**：此前仅在状态文件未生成时读取 `fd 9`；当快速请求抢先写完状态文件导致令牌未被取走时，下一次 `WAIT_UNTIL` 会直接读走遗留令牌并跌入 `sleep 1`（1000ms）粗粒度轮询。
   - **技术实现**：改为每次请求无条件按一对一节奏消费 `fd 9` 令牌，并在等待循环内优先阻塞读 `fd 9`，彻底锁死 `+180ms` 毫秒级整点准时切屏。

3. **基于 `/proc/[0-9]*/cmdline` 深度清理多看 `/bin/sh` 包装进程**
   - **技术实现**：扫描 `/proc/[0-9]*/cmdline` 精准查杀以 `sh` 进程名伪装残留的 `S96DK_run`、`DK_run`、`DK_switch`、`S96boot_finished`、`rundk.sh` 等多看脚本，并向 `kfc.log` 输出 `nice`、调频器与 `/proc/loadavg` 自检摘要。

## 2.6.3 的主要修改（7.81 天实测续航里程碑、3600mV 统一低电保护与晶振跨模态一步收敛）

基于 v2.6.2 **187.44 小时（7.81 天，100% -> 6%，平均每小时仅耗电 0.501%）** 的满电实测遥测（`kfc.log`，15,866 行；11,061 次局部刷新 **100% 命中**，0 次异常回退），针对放电末段和晶振双稳态模态跳变再做两项精细微调：

1. **已校准即启用的 `3600mV` 统一低电保护**
   - **修改理由**：此前 `3600mV`（~12% 电量）防崩保护仅在 `DRIFT_CONVERGED_STREAK >= 2` 时启用；若电量降至 9% 附近时恰逢 `streak < 2`，后台自动 Wi-Fi 仍按 `3550mV` 放行，高电流射频扫描会将末期电压直接拉崩至 `3530mV` 并触发 PMIC 频繁唤醒。
   - **技术实现**：只要 `DRIFT_CONVERGED_STREAK >= 1` 或已存在非零的自适应补偿值（`ADAPTIVE_PPM_TRIM != 0`），自动后台校时门槛统一锁定 `3600mV`（`3550mV` 仅保留给冷启动首次校准与手动按键对时），让末段电量依靠本地晶振补偿平稳走到终点。

2. **晶振跨模态跃迁一步直达（`|DRIFT_PPM| >= 8000`）**
   - **修改理由**：实测日志捕捉到 32.768 kHz 晶振从 `-5249 PPM` 突发跃迁至 `+7500 PPM`（跨度 `+12,657 PPM`）的双稳态模态切换，此前受 80% 阻尼与 `10,000 PPM` 步长上限限制需要 3~4 小时才能逐步爬坡收敛。
   - **技术实现**：在 `update_adaptive_drift_trim()` 中当真实休眠 $\ge 1800\text{s}$ 且实测残差 `|DRIFT_PPM| >= 8000` 时，启用 100% 无阻尼步长（单步上限放宽至 `16,000 PPM`），一次校准直接锚定新模态频率。

## 2.6.2 的主要修改（全场景 Wi-Fi 超时退避、校时后卡片预渲染自愈与温漂宽容度）

基于 59.1 小时实测日志（`kfc.log`，5,028 行）与外部分析评估，修复了高频连网死锁与卡片命中异常，进一步提升续航与精度：

1. **全场景 Wi-Fi 失败阶梯退避（`WIFI_FAIL_STREAK`）——彻底解决断网死锁扫频耗电**
   - **修改理由**：在 v2.6.1 中，Wi-Fi 失败退避逻辑与 `DRIFT_CONVERGED_STREAK >= 2` 绑定。当时钟未收敛或经历突发温漂时，若 Wi-Fi 路由器关机断网，系统每小时都会唤醒盲扫 20 秒（实测 59 小时内出现 23 次超时扫描，累计射频耗电达 460 秒），导致电量从 94% 骤降至 7%。
   - **技术实现**：将 `WIFI_FAIL_STREAK > 0` 阶梯退避（`1h -> 2h -> 3h -> 4h`）提升为最高优先级，彻底与收敛状态解耦。一旦网络不通立即依次拉长重试间隔，网络恢复并成功对时后瞬间重置为正常巡航间隔，兼顾断网省电与联网精度。

2. **校时后下一分钟卡片显式预渲染（`prepare_next_minute`）——杜绝 01:02 紧急回退整屏重绘**
   - **修改理由**：整点对时完成后若判定当前显示卡片无需变更（`should_keep_displayed_frame_after_sync`），旧逻辑未显式为下一个槽位生成预渲染卡片，导致 01:01 唤醒进入 01:02 时检测到缓存未就绪，触发耗时 3.8 秒的紧急回退整屏 PNG 重绘并导致 CPU 飙升。
   - **技术实现**：在对时保持当前卡片后，显式补充调用 `prepare_next_minute "$DISPLAY_SLOT"`，确保后台 Lua 进程无缝就绪，消除整点次分的偶发卡顿与额外功耗。

3. **误差熔断（`|OFFSET_MS| > 15s`）解耦与日间温漂宽容度（`CONVERGED_PPM_LIMIT=800`）**
   - **修改理由**：Kindle 4 内部 32.768kHz 晶振受昼夜温差影响存在 $\pm 600\text{ PPM}$ 自然漂移。原 350 PPM 与 5 秒上限过于严苛，导致巡航间隔无法维持且不断在 1 小时校准模式震荡；同时误差熔断位于采样过滤器之后，导致部分样本漏触发熔断。
   - **技术实现**：在解析出 `OFFSET_MS` 后第一时间解耦触发 `streak=0` 熔断；同时将巡航漂移率门槛放宽至 `800 PPM`，并将最大容忍误差动态按时长放宽（`2s ~ 10s`），稳固 2 小时巡航周期。

4. **慢晶振动态唤醒提前量（`EFFECTIVE_PPM < -3000`）**
   - **修改理由**：当硬件晶振偏慢超 -3000 PPM 时，RTC 硬件闹钟在真实物理时间中会略微延后触发，导致系统在 `:59.8` 醒来后偶发越过 `:00` 整秒边界。
   - **技术实现**：检测到晶振大幅偏慢时自动将唤醒提前量动态增加至 3 秒（`RTC_WAKE_LEAD_SECONDS + 1`），预留充裕缓冲确保高精度微秒微调在 `:00.0` 准时切屏。

## 2.6.0 的主要修改（多看热切换环境自愈、精准防抢跑校准、跑准前提下的智能省电与内存日志缓冲）

基于 57.1 小时实测日志（`kfc.log`）与多看系统（`DK_System`）切换取证，在不改变用户任何操作习惯的前提下，兼顾走时精度与超长续航进行了 7 项深度优化：

1. **启动环境自动净化（`sanitize_runtime_environment`）——彻底解决“多看热切回原生系统”后的后台满载与 I/O 卡顿**
   - **修改理由**：当 Kindle 电量耗尽自动开机进入多看系统（`DK_System`），再通过多看菜单“切换到原系统”热切换进入原生系统启动 `kfc` 时，多看残留的守护进程（`KindleApp`、`ebook`、`UsbSignal.bin`、`BatterySignal.bin`、`Charging.bin`、`notCharging.bin`、`PowerState.bin`、`suspending.bin`、`lipc-wait-event`）及非标准方式拉起的原生 `cvm`（Java 索引器扫描 `/mnt/us` 数千个文件）无法被 `/etc/init.d/framework stop` 彻底清理，导致每次唤醒期间 CPU 100% 满载、FAT32 写盘变慢 50 倍、整点全刷从 `250ms` 飙升至 `1340ms`，整机功耗翻倍。
   - **技术实现**：在 `start.sh` 停止 `framework` 后立即调用 `sanitize_runtime_environment()`，显式强杀全部多看残留进程与失控的原生后台进程（`cvm`、`mesquite`、`webreader`、`phd`、`tmd`），并确保 CPU 调频策略处于 `ondemand`，无需冷重启即可获得纯净空载的运行环境。

2. **捕获 `wifid` 连网期间“抢先改表”偏移量（`--pre-jump`）与亚秒级余数（`DRIFT_REMAINDER_MS`）精准折叠**
   - **修改理由**：Kindle 原生 `wifid` 偶发在 `wait_for_wifi()` 等待连网的十几秒内抢先调表（如实测 `08:00` 在 `sntp.lua` 启动前将系统时间拨慢 14 秒），导致 `sntp.lua` 测出假 `0ms` 偏移而漏校准；同时 1 小时短周期下每分钟整秒回拨的未满 1 秒余数（`DRIFT_REMAINDER_MS`）会叠加在 `OFFSET_MS` 上，偶发把已跑准的 `streak=1` 误清零。
   - **技术实现**：在开启 Wi-Fi 前记录 `(PRE_WIFI_EPOCH, SYNC_START_TIME)`，连上 Wi-Fi 后对比单调时钟耗时，若发现系统时间已被后台跳变 `>= 2s` 则通过 `--pre-jump` 传入 `sntp.lua` 并计入总频偏；同时在 `update_adaptive_drift_trim()` 中将未满 1 秒的 `DRIFT_REMAINDER_MS` 折叠回真实偏移量，消除整秒取整带来的量化误差。

3. **兼顾走时精度与电量的“跑准门控”Wi-Fi 退避与低电保护**
   - **修改理由**：当路由器夜间断网或信号不佳时，每小时盲扫 20~38 秒极其耗电；而在放电末期（`< 3600mV`）开启 Wi-Fi 的大电流脉冲会直接拉崩电池电压（实测 1 小时内从 `21%` 跌至 `8%`）。但若本地时钟尚未跑准就停用 Wi-Fi，又会牺牲走时准确性。
   - **技术实现**：严格以 **`DRIFT_CONVERGED_STREAK >= 2`（连续 2 次实测验证本地时钟已跑准）** 作为省电策略门控：
     - **未跑准时（`streak < 2`）**：坚持每 **1 小时** 整点尝试 Wi-Fi 校时，且低电门槛保持在 `3550mV`（~3%），全力优先把时间校准；
     - **已跑准后（`streak >= 2`）**：进入 6 小时巡航；若巡航到期遇上路由器断网连续超时，按 `1h -> 3h -> 6h` 阶梯退避；且当电池电压 `< 3600mV`（~12%）时自动跳过后台 Wi-Fi，依靠已验证精准的本地漂移补偿平稳走完末期电量。

4. **同分钟连续 `early hardware wake` 防唤醒风暴保护（`EARLY_WAKE_COUNT_IN_MINUTE`）**
   - **修改理由**：在 `4%` 极低电量下，PMIC 低电中断持续触发，2 秒快速重休眠会导致单分钟内反复挂起/唤醒 8~9 次（最后 1 小时触发 66 次）。
   - **技术实现**：记录单分钟内非按键提前唤醒次数 `EARLY_WAKE_COUNT_IN_MINUTE`：第 1 次仍按 `2s` 快速重休眠；若同一分钟内再次触发非按键唤醒，则自动转为保持唤醒 `IDLE_SUSPEND_SECONDS`（15s），彻底杜绝单分钟高频挂起震荡。

5. **内存日志缓冲（`/tmp/kfc/kfc.log.buf`）与每分钟热路径减负**
   - **技术实现**：`:01 ~ :59` 分钟的常规日志先写入内存盘 `/tmp/kfc/kfc.log.buf`（`tmpfs` 零闪存 I/O），仅在整点 `:00`、按键交互、Wi-Fi 校时、退出程序或低电量（`< 3600mV`）时批量刷入 `/mnt/us/extensions/kfc/logs/kfc.log`，砍掉 98% 的 FAT32 写盘唤醒；同时将 `full_refresh` 日志移出 `eips` 计时窗口，并移除非 Debug 模式下的冗余 `date +%s` 子进程 Fork。

## 2.5.9 的主要修改（基于 7.75 天单次满电实测：修复 6 小时巡航误退回、消除整点倒退双刷与低电伪唤醒空等）

基于 v2.5.8 连续 **186.1 小时（7 天 18 小时，从 100% 满电跑至 3% 低电，共 14,581 行日志）** 的全周期实测遥测分析，针对日志中暴露出的 4 个深层细节问题进行了精准优化：

1. **修复 6 小时长间隔巡航被“固定 2000ms 偏移门槛”误杀退回 1 小时模式的问题**
   - **修改理由**：此前 `update_adaptive_drift_trim()` 使用固定的 `|OFFSET_MS| <= 2000`（2 秒）判断收敛。在 1 小时周期下残差 `283 ppm` 对应偏移 `976ms <= 2000ms`；但一旦 `streak=2` 切入 **6 小时巡航模式（休眠 ~20,745s）**，同样极准的 `283 ppm`（每小时误差不到 1 秒）在 6 小时后累计偏移为 `5,879ms > 2,000ms`，导致每次睡满 6 小时后立刻被误判为“未收敛”并踢回 1 小时模式（实测 186 小时内仍发起了 167 次 Wi-Fi 对时）。
   - **技术实现**：将最大允许收敛偏移 `CONVERGED_MAX_OFFSET_MS` 改为按实际休眠时长动态缩放（`duration * 350 / 1000`，单小时保底 `2000ms`），并将残差率门槛微调至 `350 ppm`（吸收 `date +%s` 整秒截断带来的 `~290 ppm/h` 量化噪声），同时将有效校准时长上限从 8 小时（`28800s`）扩展至 24 小时（`86400s`），确保长间隔巡航真正稳定驻留。

2. **根除整点对时拨慢时钟引发的“`:00 -> :59 -> :00` 画面倒退与双倍全屏刷新”**
   - **修改理由**：整点 `:00:00` 完成全刷后开启后台 Wi-Fi 对时（通常在 `:00:09` 完成）。若此前累积偏快 10~28 秒，SNTP 会将系统时间拨回 `:59:32 ~ :59:59`。此前代码因 `CURRENT_MIN (:59) != CURRENT_FRAME_EPOCH (:00)`，会先把刚刷成 `:00` 的屏幕全刷退回 `:59`，十几秒后到了 `:00:00` 又再次全刷 `:00`（实测发生 10 次，多消耗 20 次全屏渲染与全刷电量）。
   - **技术实现**：新增 `should_keep_displayed_frame_after_sync()`，当自动对时将系统时间拨回已上屏整点前的 45 秒以内（`1 <= CURRENT_FRAME_EPOCH - SYSTEM_NOW <= 45`）时，直接保留屏幕上的 `:00` 画面与已预渲染的 `:01` 局部数字帧，清空旧的单调时钟边界缓存并直接休眠至 `:00:58`，彻底消除画面倒退闪烁与双倍全刷。

3. **区分低电量 PMIC 硬件伪唤醒与真实按键唤醒，消除 15 秒无谓空亮**
   - **修改理由**：在电量低于 19% 时，PMIC 电池阈值硬件中断偶发在挂起后 2~3 秒（`:03` 秒）无按键唤醒内核（实测发生 23 次）。此前只要 `RTC_WOKE_EARLY=1` 就无条件重置 15 秒 `IDLE_SUSPEND_SECONDS` 交互窗口，导致每分钟清醒时间从 3.5 秒暴增至 20 秒以上。
   - **技术实现**：提前唤醒后先执行 `pause_briefly`（100ms）等待按键守护进程落盘，随后检查 `[ -f "$KEY_EVENT_FILE" ]`——仅在确有物理按键时才开启 15 秒交互窗口；若为无按键硬件伪唤醒，仅保留 2 秒缓冲即重新进入 RTC 深度休眠。

4. **对齐 `LATEST_SUSPEND_CLOCK` 与最小 5 秒闹钟门槛，消除无效挂起告警**
   - **修改理由**：`wait_for_event_or_minute()` 原设 `LATEST_SUSPEND_CLOCK=$((WAKE_CLOCK - 1))`（`:57`），而 `try_rtc_suspend()` 要求休眠时长至少 `>= 5s`（`<= :53`）。当 `:57` 唤醒并执行 `setback 1s` 退至 `:56` 时，会误调 `try_rtc_suspend` 被拒并打印 `RTC suspend unavailable` 告警且触发 `sleep 1`。
   - **技术实现**：将 `LATEST_SUSPEND_CLOCK` 统一设为 `$((WAKE_CLOCK - 4))`，与 5 秒最小硬件闹钟门槛完全对齐。

## 2.5.8 的主要修改（双工管道消除 `sleep 1` 盲等、微秒级 FFI 对齐与物理波形安全回睡）

通过对真机 `/proc/uptime` 内核单调时钟的逐秒剖析，定位到 Kindle 4 原生 BusyBox 1.7.2 因缺失 `usleep` 导致所有 `sleep_ms` / `pause_briefly` 退化为 `sleep 1`（每分钟在用户态白白空等 6.0 秒），在严格保留实机标定的物理刷新时长（局刷 800ms / 全刷 1400ms）与 2 秒提前唤醒裕量的前提下，进行了底层重构：

1. **双工响应管道（`RENDER_REPLY_FIFO`）实现 0 毫秒 IPC 唤醒**
   - **修改理由**：此前 `wait_renderer_reply()` 发送指令后若第 1 毫秒未见状态文件，立刻调用 `pause_briefly` 盲睡 1 整秒，导致 `ADJUST`（实际 0.5ms）、`PREPARE`（实际 2ms）、`DISPLAY`（驱动返回 20~30ms）每次通信都白白卡顿 1 秒。
   - **技术实现**：新增 `render.reply` 响应通知管道（`fd 9`），`render_server.lua` 写完状态文件即刻通过管道唤醒主进程，0% CPU 轮询、0 毫秒盲等延迟，且渲染服务异常退出时内核自动关闭写端返回 EOF 绝不死锁。

2. **同步直通预渲染与墨水屏物理波形保护窗口（`DISPLAY_SETTLE_DEADLINE_CS`）**
   - **修改理由**：此前每分钟预渲染都会 `fork` 后台子进程并让主循环在 `wait_for_event_or_minute` 中轮询等待，叠加两次 `sleep 1` 后直到 `:03.5` 秒才能进入深度休眠；但同时 Kindle 4 的 `FBIO_EINK_UPDATE_DISPLAY_AREA` 驱动是异步返回的（20~30ms 即返回），若立即挂起会截断正在扫描的墨水屏物理波形（800ms）并留下竖向残线。
   - **技术实现**：
     - 当持久渲染服务就绪时，`PREPARE`（耗时仅 2ms）在触发刷屏后直接在主进程内同步完成（与墨水屏硬件扫描完全并行重叠）；
     - 严格遵循实机测定的 `PARTIAL_REFRESH_DURATION_MS=800` / `FULL_REFRESH_DURATION_MS=1400`（外加 200ms 电荷泵放电余量，即局刷 1000ms、全刷 1600ms）设定 `DISPLAY_SETTLE_DEADLINE_CS`；
     - `try_rtc_suspend()` 在挂起前通过 `usleep`（0% CPU）精确等待物理波形完整走完，在 **`:00.6` 秒安全进入 `echo mem` 深度休眠**（相比此前 `:03.5` 秒回睡，每分钟多睡 ~3 秒且彻底杜绝竖向刷新残线）。

3. **LuaJIT FFI 微秒级时钟对齐（`WAIT_UNTIL` / `SLEEP_MS`）与防短闹钟假死**
   - **修改理由**：`date +%s` 仅有整秒精度（存在 0~990ms 截断抖动），且 BusyBox `sleep 1` 总是睡过头 420ms。
   - **技术实现**：在 `render_server.lua` 中接入 C 标准库 `gettimeofday` 与 `usleep`，新增 `WAIT_UNTIL` 与 `SLEEP_MS` 指令，保留实机验证的 `RTC_WAKE_LEAD_SECONDS=2` 吸收硬件唤醒抖动，再以微秒级精度睡眠至 `-400ms` 触发刷屏；同时将最小挂起闹钟门槛提高至 `5` 秒防止 `mxc_rtc.0` 短闹钟假死。

4. **动态收敛校时间隔（`DRIFT_CONVERGED_STREAK`）、真实休眠分母与热路径零 Fork**
   - **多次跑准后再切长间隔**：新增 `DRIFT_CONVERGED_STREAK` 连续收敛计数。未收敛时（连续满足 `|DRIFT_PPM| <= 350` 且误差 $\le 5\text{s}$ 不足 2 次）强制每 **1 小时** 整点校时快速锁死频偏；连续 2 次验证跑准后自动切换至 `AUTO_TIME_SYNC_INTERVAL_HOURS`（默认 **2 小时**，上限 2 小时）低功耗巡航；一旦实测偏差超过 15 秒立刻触发误差熔断退回 1 小时模式强校准；彻底移除 120 秒拒学限制，避免大温差下校准死锁；
   - **真实休眠分母**：在 `try_rtc_suspend()` 中累加真实休眠秒数 `ACCUMULATED_SLEPT_SECONDS`，自适应漂移校准直接以实际休眠时间作为分母计算残差 PPM，彻底消除按键亮屏或对时耗时对晶振学习值的干扰；
   - **热路径零 Fork**：将每分钟热路径上的 `$(cat ...)` 与 `$(printf ...)` 全部替换为 POSIX Shell 内置 `read -r` 与参数展开，并将日志大小检查改为整点执行，每天减少约 5.5 万次子进程创建开销。

5. **休眠失败 `ash` 致命错误防护与孤儿 RTC 闹钟清理**
   - **修改理由**：在整点对时超时关闭 Wi-Fi 后立即尝试 `try_rtc_suspend` 时，若无线网卡驱动（`ar6000` SDIO）仍在注销中，内核会拒绝 `echo mem`。Kindle 4 原生 BusyBox 1.7.2 的 `echo` 内建命令会将内核写入失败原样返回为退出码 `-1`，而 `ash` 解释器将 `return -1` 视为非法数字致命错误直接杀死 `start.sh` 进程；退出信号触发 `cleanup` 重新拉起 Kindle 原生框架（用户看到“跳出程序”），但此前预设的硬件 RTC 闹钟未被清除，随后在原生 Java 框架启动期间触发未处理的硬件中断导致整机死锁（“死机只能强制重启”）。
   - **技术实现**：
     - 在 `try_rtc_suspend` 中对 `SUSPEND_RAW_STATUS` 进行类型与范围清洗（将负数统一转为 `1`），并在休眠被内核拒绝时立即向 `/sys/devices/platform/mxc_rtc.0/wakeup_enable` 写入 `0` 解除硬件闹钟；
     - 在 `finish_time_sync` 关闭 Wi-Fi 后引入 3.0 秒驱动注销缓冲期（`WIFI_SETTLE_DEADLINE_CS`），防止过早向内核请求挂起；
     - 在 `cleanup` 拉起官方框架前显式解除残留的硬件 RTC 闹钟，彻底根除开机过程硬件中断风暴死锁隐患。

## 2.5.7 的主要修改（修复预渲染帧 Epoch 错位拒绝、消除唤醒 1 秒盲等与锁死整点电量）

基于 46 小时（4,844 行日志）的实测追踪，修复了 2.5.6 中因平移帧目标时间戳引发的连锁回归问题：

1. **根除 `next-minute frame rejected` 预渲染帧拒绝与整点对时超时**
   - **修改理由**：2.5.6 在休眠唤醒执行 `drift clock adjust`（每 3~4 分钟拨快 1 秒）时，顺带给 `NEXT_DISPLAY_CLOCK`、`NEXT_FRAME_EPOCH` 和 `CURRENT_FRAME_EPOCH` 加上了 `+1s`。这破坏了帧目标时间戳必须是整分钟（`% 60 == 0`）的不变量，导致预渲染缓存的整分帧（`...00`）与变动后的目标（`...01`）失配，46 小时内触发 606 次帧拒绝并退回耗时 8 秒的同步全屏 PNG 渲染；同时导致 `NEXT_DISPLAY_CLOCK` 每小时偏离整点 15~19 秒，使整点刷新落入真实时间的 `:30s ~ :58s`，直接撞上 `time_sync.sh` 的 `:38s` 截止线（22 次自动对时失败 18 次），且同向平移抵消了时钟漂移补偿。
   - **技术实现**：移除对 `NEXT_DISPLAY_CLOCK`、`NEXT_FRAME_EPOCH` 和 `CURRENT_FRAME_EPOCH` 的偏移累加，严格保持分钟级整分对齐；唤醒调表后仅清空 `REFRESH_BOUNDARY_UPTIME_CS` 与 `REFRESH_PLANNED_START_UPTIME_CS` 让高精度计时器重新锚定。

2. **消除 Kindle 4 BusyBox `sleep 1` 导致的唤醒后 1000ms 盲等延迟**
   - **修改理由**：Kindle 4 原生 BusyBox 1.7.2 不支持 `usleep` 和小数秒 `sleep`，`pause_briefly()` 实际退化为整整 1 秒的 `sleep 1`。此前在正常 RTC 定时唤醒后无条件执行了一次 `pause_briefly`，导致 `rtc_late=1`（`:59` 秒唤醒）时白白睡过 `:00` 秒边界，产生 `1420ms` 延迟。
   - **技术实现**：仅在提前唤醒（`RTC_WOKE_EARLY=1`，如按键中断唤醒）轮询事件时才调用 `pause_briefly`，正常定时唤醒后立即进入 `/proc/uptime` 厘秒级对齐。

3. **非整点重绘严格复用已锁定的整点开路电量**
   - **修改理由**：当整点对时成功重锚或异常回退触发 `render_current_frame()` 时，此前代码会重新调用 `get_battery_level()`，此时 Wi-Fi 刚关闭，采样到负载压降后的虚低电压。
   - **技术实现**：在 `render_current_frame()` 与回退分支中优先复用已锁定的 `CURRENT_FRAME_BATTERY`，确保全天电量仅在整点休眠唤醒的纯净开路状态（OCV）更新一次。

## 2.5.6 的主要修改（整点零跳帧、开路电压稳态采样与续航大幅翻倍）

基于 52.7 小时（4,688 行日志）的实测深度分析，针对整点跳帧、电量采样负载干扰、二次全屏刷新以及续航瓶颈进行全方位重构：

1. **整点零跳帧与 Wi-Fi 异步并发（彻底根除 `:01` 分漏帧）**
   - **修改理由**：此前版本在整点 `:00` 刷新后，主循环串行阻塞在 Wi-Fi 对时上。当网络延迟导致对时超过 1 分钟时，主循环直接跨过 `:01` 分钟线并将时钟目标推进到 `:02`，导致屏幕上直接跳过 `:01` 分钟（如实测 `18:01`、`21:01` 整分钟丢失）。
   - **技术实现**：
     - **优先预渲染**：整点全刷上屏后，**第一时间**向持久渲染管道发送预渲染指令生成 `:01` 帧（仅耗时 ~80ms），确保下一分钟字模提前就绪；
     - **后台异步对时**：将对时移至主循环异步事件管理，主循环不再被 `wait` 阻塞；
     - **硬截止时间（Hard Minute Deadline）**：在 `time_sync.sh` 中设置 `:40` 秒硬超时，若整点 40 秒前仍未完成对时，立刻切断 Wi-Fi 并释怀退出，严禁跨越分钟边界；
     - **防跳帧平滑重锚**：对时完成后若系统分钟未跨界，平滑校准虚拟调度时钟而不闪烁重绘屏幕；若极端情况下跨越分钟，优先补刷当前分钟，坚决杜绝跳字。

2. **开路电压（OCV）稳态采样与消除 `:01` 二次全刷**
   - **修改理由**：此前采样电量与 Wi-Fi 开启同时进行，受 Wi-Fi 300mA 脉冲负载压降（IR Drop）干扰，采出虚低 80mV 的电压，导致电量反复横跳（如 100%->92%->100%）；且因整点使用的是旧电量，采样更新后导致 `:01` 分钟被迫再次执行全屏 PNG 刷新，连带引起 `:02` 分钟 2.7 秒的严重延迟。
   - **技术实现**：
     - 改为在整点刚从 53 秒深度休眠唤醒的纯净开路状态（开启 Wi-Fi 和全屏刷新之前）第一时间采样物理开路电压（OCV），直接锁定为该小时全局电量，彻底消灭 `:01` 二次全刷和 `:02` 唤醒延迟；
     - 默认将 `BATTERY_REFRESH_SETTLE_SECONDS` 设为 `0`，砍掉整点 25 秒无谓清醒等待；
     - 增加非充电状态下的单调放电滤波，防止温度波动导致百分比回弹。

3. **消除 420ms / 1420ms 双峰刷新延迟**
   - **修改理由**：休眠唤醒执行时钟回拨 (`setback 1s`) 时，系统墙钟退后 1 秒但调度参考时间未同步平移，导致日志推算的目标 uptime 产生 1000ms 阶跃跳变。
   - **技术实现**：回拨系统时间的同时同步连带回拨 `NEXT_DISPLAY_CLOCK` 与帧 Epoch，使刷新延迟稳定收敛在毫秒级基准。

4. **整机续航大幅跃升（从 ~46h 翻倍至 100~140+ 小时 / 4~6天）**
   - 鉴于 `learned_ppm.trim` 经自适应控制器学习后已在闪存固化收敛（物理残差 $<0.3\,\text{s/h}$），将默认 `AUTO_TIME_SYNC_INTERVAL_HOURS` 调整为 `4` 小时，Wi-Fi 射频发射频次减少 75%；
   - `TIME_SYNC_TIMEOUT` 下调至 20 秒，`RTC_WAKE_LEAD_SECONDS` 微调至 2 秒；
   - 增加极低电量（< 3600mV）阻尼保护，防止临死低压晶振失谐破坏收敛 Trim。

## 2.5.5 的主要修改（整点强制校时、动态阻尼系数与 Trim 跨重启持久化）

基于 48.5 小时实测日志中暴露的冷启动空窗期与收敛爬坡问题，进一步完善闭环自适应学习器：

1. **整点强制校时与消除开机 93 分钟空窗期**
   - **修改理由**：此前版本在开机对时成功后直接记录了自动校时时间戳，导致首个整点（如 18:27 启动，19:00 未满 55 分钟）被跳过，白白在错误基准下狂跑 93 分钟并累积数十秒偏差。
   - **技术实现**：开机对时独立记录冷却时间戳（`LAST_SYNC_EPOCH`），开机后的第一个整点及 `AUTO_TIME_SYNC_INTERVAL_HOURS=1` 的每一个整点，只要距离上次任意对时超过 300 秒（5分钟防重复），**一律强制触发整点自动校时**；同时将自适应采样的最小时间跨度由 1800 秒缩短至 600 秒（10分钟），确保首个整点即刻完成闭环漂移学习。

2. **动态阻尼系数（冷启动大残差时大步走，稳态小步微调）**
   - **修改理由**：固定 0.5 阻尼步长在冷启动初始基准与实际硬件相反（偏差超 10000 PPM）时，需要 5~6 个周期（5~6 小时）才能逐级逼近。
   - **技术实现**：引入分段变步长控制：
     - **大残差区间（$|\Delta \text{PPM}| \ge 3000$）**：采用 80% 步长（`DRIFT_PPM * 4 / 5`，步长上限放宽至 10000 PPM），1~2 小时内快速一步锁定真实物理频偏；
     - **过渡区间（$1500 \le |\Delta \text{PPM}| < 3000$）**：采用 60% 步长（`DRIFT_PPM * 3 / 5`）；
     - **稳态微调区间（$|\Delta \text{PPM}| < 1500$）**：维持 50% 临界阻尼（`DRIFT_PPM / 2`），滤除网络延迟与测量噪声。

3. **Trim 跨重启持久化存储（开机即稳态）**
   - **修改理由**：此前 Trim 仅存于 `/tmp` 内存盘，重启后历史学习值丢失，每次都需要重新学习 5 小时。
   - **技术实现**：自适应收敛的 Trim 同步持久化写入闪存（`learned_ppm.trim`），开机第一秒自动恢复，冷启动直接进入毫秒级稳态。

## 2.5.4 的主要修改（闭环自适应漂移补偿解耦电压、支持负向反拨与防积分饱和）

基于 137 小时（96 次成功校时）的完整放电实测日志，彻底解耦了此前假设的“电压分段 PPM 曲线”，并重构了闭环自适应控制器：

1. **移除静态电压分段 PPM 查表曲线**
   - **修改理由**：实测还原的晶振未补偿漂移显示，走快/走慢（约 -13 s/h 至 +22 s/h）并非由供电电压决定（在 3700~3567mV 低压段仍稳定快走 ~20 s/h，而此前 2.5.2 曲线在 3950mV 以下将补偿归零，导致时钟严重偏快）。时钟漂移突变与休眠唤醒整秒截断的 `rtc_late` 状态转移直接相关，与电池电压无对应关系。
   - **技术实现**：移除电压分段衰减，基础 PPM 固定为纯基准值（默认 5400 PPM），由整点 SNTP 闭环自适应算法直接动态学习并跟踪当前状态漂移。

2. **支持负向 PPM（时钟走慢时自动向前快拨）**
   - **修改理由**：在实测运行中，设备曾进入走慢模式（约 -10 s/h）。由于原逻辑只允许 `EFFECTIVE_PPM >= 0`（仅支持向后回拨），导致无法对走慢做任何正向补偿。
   - **技术实现**：生效 PPM 范围放宽为 `[-8000, +12000] PPM`。新增 `calc_drift_adjustment` 工具函数，支持带符号的整秒补偿计算与毫秒级余数跨休眠传递。当 PPM 为负时，休眠唤醒后自动执行向前推进时钟。

3. **防积分饱和（Anti-windup）与更宽的学习步长**
   - **修改理由**：原 Trim 限制在 $\pm 3000$ 且单次步长限制在 1500 PPM，导致漂移发生突变时积分器需要数小时甚至半天才能爬升到有效范围，且容易在失效方向发生积分饱和。
   - **技术实现**：单次步长上限放宽至 6000 PPM；积分微调上限与有效 PPM 动态范围严格联动（`TRIM_MAX = DRIFT_PPM_MAX - BASE_PPM`，`TRIM_MIN = DRIFT_PPM_MIN - BASE_PPM`），防止无意义饱和积累；同时增加离群值与超限样本过滤。在历史日志离线回放中，新算法将平均绝对误差由 8.5 s/h 进一步压低至 5.0 s/h。

## 2.5.3 的主要修改（闭环动态自适应 PPM 晶振漂移校准）

针对不同个体的硬件晶振离散度、环境温漂及器件老化，在 2.5.2 开环前馈电压分段补偿的基础上，引入了**基于整点 NTP 实测偏差的闭环自适应学习算法**（`AUTO_DRIFT_CALIBRATION=1`）：

1. **基于上一次测得时间的闭环动态 PPM 修正**
   - **修改理由**：尽管 2.5.2 已经建立了针对供电电压的基准 PPM 补偿曲线（5400 PPM），但不同台 Kindle 硬件晶振的初始频偏存在个体离散度（±5~10 PPM），且室内环境温度变化（如昼夜温差）和晶体老化也会带来持续性频移。如果仅使用固定的前馈查表，长期运行后仍会累积数秒偏差。
   - **技术实现**：
     - `sntp.lua` 在每次成功联网校时时，精确记录与上一次校准间隔时长 $T_{\text{elapsed}}$ 以及本次测得的残留时钟偏差 $\Delta t$，计算上一周期的实际漂移率 $\Delta \text{PPM} = \frac{-\Delta t}{T_{\text{elapsed}}} \times 10^6$，并导出至运行时状态文件 `/tmp/kfc/last_sntp_sync`。
     - `start.sh` 在每次成功同步后读取该残留频偏，采用带阻尼的学习算法（学习因子 $\alpha = 0.5$），计算本轮调节步进 $\text{Step} = \Delta \text{PPM} / 2$（单次步进限制在 $\pm 1500\text{PPM}$ 以内，防止网络抖动引起超调振荡）。
     - 将累积积分微调值 $\text{Trim}$（范围限制在 $[-3000, +3000]\text{PPM}$）叠加到当前电压前馈基准上：
       $$\text{Effective PPM} = \text{clamp}(\text{Base}(V) + \text{Trim}, 0, 8000)$$
     - 每次休眠恢复时实时计算生效 PPM，彻底实现每台设备自适应微调至 0 误差运行。
2. **容错机制与离线稳态保持**
   - 仅在校时间隔介于 30 分钟至 3 小时之间（$1800\text{s} \le T_{\text{elapsed}} \le 10800\text{s}$）且实测偏差在合理范围（$|\Delta t| \le 60\text{s}$）内才触发学习，过滤异常网络响应。
   - 当遇到 Wi-Fi 连接失败、网络超时或处于离线模式时，系统自动保持上一轮已收敛的微调值，不退化、不丢失已学到的晶振特性。
   - 配置文件升级为 `SETTINGS_VERSION=6`，默认开启 `AUTO_DRIFT_CALIBRATION=1`。

## 2.5.2 的主要修改（实测 PPM 曲线优化与低电防掉电保护）

根据 150 小时（6.21 天）的实机全周期放电日志，重点对不同电压阶段的硬件晶振频偏补偿和低电量运行稳定性进行了深度优化：

1. **电压分段连续线性 PPM 补偿（消除高压段残留走快）**
   - **修改理由**：实测表明，在高电压阶段（$\ge 4050\text{mV}$），Kindle 4 硬件 32.768kHz 晶振走快约 18.5 秒/小时。原默认值 `PPM=1414` 仅扣减约 4.8 秒/小时，仍残留约 13.7 秒/小时的快漂；在过渡区间（$3950 \sim 4050\text{mV}$），走快速率随电压下降线性收敛至 0 秒/小时（4000mV 处约为 8.2 秒/小时）；低于 3950mV 后晶振反转走慢。
   - **技术实现**：新增 `calc_effective_ppm()` 线性分段插值函数，并将基准 PPM 默认值从 1414 升级至 **5400**：
     - $\ge 4050\text{mV}$：满额生效基准 PPM（5400，对应扣减 ~18.3s/h，将高压段时钟漂移压缩至 ±1s 级别）
     - $3950\text{mV} \sim 4050\text{mV}$：100mV 跨度内线性递减至 0（例如 4000mV 处生效 2700 PPM，抵消 ~9.1s/h 漂移）
     - $< 3950\text{mV}$：100% 抑制回拨补偿（`EFFECTIVE_PPM=0`），避免加剧硬件走慢
     - 支持在 `settings.conf` 中自定义基础 PPM，函数按同等比例动态缩放。

2. **新增低电压自动跳过 Wi-Fi 保护（防止低电脉冲瞬断）**
   - **修改理由**：在实机放电截止测试中，当电池降至 3432mV（3%）极低状态时，整点自动校时开启 Wi-Fi 射频模块产生的 200~300mA 脉冲电流导致电池端电压瞬间跌落（Voltage Sag），触碰了 PMIC 低压关机保护阈值（Brownout）。
   - **技术实现**：在每小时自动校时与偏差检测中增加电压判定。当检测到物理电压低于 3550mV（约剩余 7% 电量）时，自动跳过 Wi-Fi 开启和网络同步，由本地 RTC 继续走时，避免 Wi-Fi 瞬态电流导致提前掉电，保障设备平稳耗尽剩余电量。

## 2.5.1 的主要修改（实测优化与 Bug 修复）

本次更新根据 144.5 小时（约 6 天）的实机完整放电日志与长周期运行数据，重点解决了电量显示失真、整点自动校时间隔跳过以及低压下时钟逆向漂移的问题：

1. **实机放电曲线校准的物理电压电量估算（解决 0% 电量常驻问题）**
   - **修改理由**：Kindle 4 硬件库仑计（`gasgauge-info -c`）在频繁深度休眠（Suspend-to-RAM）及老化电池场景下存在严重的电荷积分衰减问题。在长达 144.5 小时的完整放电测试中，原库仑计仅运行 18 小时（电池电压仍高达 4038mV）就提前归零显示 0%，导致设备在 0% 状态下继续运行了 127 小时（占整机总续航的 88%），电量显示严重失真。物理电压不会随休眠积分漂移。
   - **技术实现**：新增 `get_battery_voltage()`（读取 `gasgauge-info -v` 与 sysfs 节点）及 `calc_battery_from_voltage()`。通过实测放电数据建立分段非线性插值模型（$\ge 4120\text{mV} \to 100\%$、$4050\text{mV} \to 85\%$、$3950\text{mV} \to 70\%$、$3850\text{mV} \to 55\%$、$3770\text{mV} \to 40\%$、$3700\text{mV} \to 25\%$、$3620\text{mV} \to 15\%$、$3520\text{mV} \to 5\%$、$3420\text{mV} \to 1\%$，实测关机临界约 3413mV）。`get_battery_level()` 优先依据物理电压计算电量，库仑计仅作为降级备选。

2. **修复整点自动网络校时（SNTP）间隔判断跳过 Bug**
   - **修改理由**：自动网络校时在整点执行，但由于开启 Wi-Fi、DHCP 协商及 SNTP 通信耗时约 6~10 秒，实际校时成功记录的时间戳通常落在整点的 `00:07` 或 `00:09`。当下一次整点到来时（如设定为每 1 小时校时一次），当前检查时间恰好是 `XX:00:00`，距离上次成功校时的经过时间仅约 3591~3594 秒，严格小于 3600 秒，导致当次整点被误判为“未到间隔”而跳过，使得 1 小时自动校时退化为 2 小时一次。
   - **技术实现**：在整点校时判断逻辑中引入 300 秒（5 分钟）的提前容差裕量（`AUTO_TIME_SYNC_INTERVAL_HOURS * 3600 - 300`），保证每次到期整点均能 100% 稳定触发自动校准。

3. **电压自适应抑制 RTC 晶振休眠漂移补偿**
   - **修改理由**：实测表明 Kindle 4 硬件 32.768kHz 晶振频偏会随电池电压下降而改变。在满电高压阶段（$\ge 3950\text{mV}$，前 24 小时左右），晶振偏快，配置 `PPM=1414`（约每小时快 5 秒）进行时钟回拨补偿有效；但在中低电压阶段（$< 3950\text{mV}$），晶振受供电影响硬件本身已变慢（实测走慢约 15 秒/小时），若继续扣减回拨，反而会导致时钟被额外往后拨慢（累计走慢达到 +21 秒/小时，造成严重的逆向滞后）。
   - **技术实现**：休眠补偿逻辑动态读取当前电池电压，当电压低于 3950mV 时自动将生效补偿置零（`EFFECTIVE_PPM=0`），自适应抑制逆向时钟漂移。

4. **实时电池电压遥测与日志记录**
   - **修改理由**：便于直观排查电池放电曲线与健康状态，并为跨进程状态共享提供依据。
   - **技术实现**：启动时及每次整点采样后，记录精确毫伏数到日志（如 `battery refresh sample: old=85 new=85 (4052mV)`），并将电压写入运行时文件 `$RUNTIME_DIR/battery.volt`。

## 2.5.0 的主要修改

本次更新重点改善 Kindle 4 长时间休眠运行时的校时、漂移补偿和耗时统计：

- 新增按小时配置的自动 SNTP 校时；只在距离上次成功校时达到设定间隔后的整点执行，失败会在下一整点重试。
- 新增不会设置系统时间的被动 NTP 偏差检测，以及可配置的 `RTC_DRIFT_COMPENSATION_PPM` 休眠时钟补偿。
- Wi-Fi 关闭时同时应用 Kindle 硬件 RF kill；启动、手动和计划校时之外保持无线关闭。
- Wi-Fi 联网、校时总耗时和整点电池稳定等待改用 `/proc/uptime` 单调计时，不受 SNTP 前后拨动系统时间影响。
- 无按键 15 秒后进入 RTC Suspend；整点全刷后等待 25 秒读取最终电量，不再逐秒查询或记录电池状态。
- 修复 `--check-only` 仍会修改系统时间，以及任意正数自动校时间隔都会退化为每小时校时的问题。
- 日志上限调整为 4 MiB，设置格式升级到版本 5。

详细版本记录见 [CHANGELOG.md](CHANGELOG.md)。

## 功能

- 四种屏幕方向：竖屏按键在下、竖屏按键在上、横屏按键在右、横屏按键在左
- 12 小时制与 24 小时制
- 浅色与深色主题
- 公历日期、星期和农历日期
- 电量百分比精确到小数点后一位（Kindle 4 的电量来源仍为整数，因此末位通常是 `.0`）
- 抖音美好体，数字、AM/PM 和电量文字使用同一字体
- 提前生成下一分钟变化的数字区域，并尝试让墨水屏刷新过程跨过整分钟边界
- 启动、每个整点和成功校时后执行全屏清除并重画
- 返回键可随时强制全刷；Home 安全退出
- 键盘键直接使用 KOReader LuaSocket SNTP 手动校时
- 支持按小时配置的后台自动校时和可选被动偏差检测
- 默认使用阿里云 `ntp1.aliyun.com`、`ntp2.aliyun.com`、`ntp.aliyun.com`
- 实体键实时控制，设置会写入 `settings.conf` 并在下次启动时保留
- 启动前先验证首帧，渲染失败时不会先关闭 Kindle 原界面
- 时钟运行时关闭 Wi-Fi，仅校时时临时开启；退出后恢复启动前状态
- 启动或最后一次按键后清醒 15 秒，随后在分钟间隔进入 RTC Suspend；电源键可人工唤醒
- 普通分钟通过 eInkFB 局部刷新变化数字；整点、设置变化和故障回退仍使用完整 PNG
- 显示分钟从启动或 SNTP 校准建立的时间锚点按 60 秒推进
- 帧、PID 和事件位于 `/tmp/kfc`，日志持久保存在 `kfc/logs`

## 已测试环境

- Kindle 4 Non-Touch（K4NT）
- Kindle 固件 4.1.4
- 已越狱并安装 KUAL
- KOReader 位于 `/mnt/us/koreader`

其他 Kindle 型号的分辨率、Framebuffer 旋转和实体键码可能不同，目前不保证兼容。

## 前置条件

1. 已越狱的 Kindle 4 Non-Touch。
2. 已安装 [KUAL](https://www.mobileread.com/forums/showthread.php?t=203326)。
3. 已安装 [KOReader](https://github.com/koreader/koreader)，且目录为 `/mnt/us/koreader`。

本项目调用 KOReader 自带的 LuaJIT、FreeType 和 BlitBuffer 完成渲染，但不会修改 KOReader。

## 安装

1. 从 [Releases](https://github.com/Arrow36/kindle4-flip-clock/releases) 下载最新版 ZIP 并解压。
2. 通过 USB 将整个 `kfc` 文件夹复制到 Kindle 的 `extensions` 目录。
3. 最终路径必须是：

   ```text
   /mnt/us/extensions/kfc
   ```

4. 安全弹出 Kindle。
5. 在 KUAL 中选择 `kfc`。

不要重命名 `kfc` 文件夹；当前脚本使用固定路径。

### 从旧版本升级

2.2.3 已将扩展目录从 `kclock` 改为小写 `kfc`。升级前先退出正在运行的时钟，并备份旧目录中的 `settings.conf`。2.5.0 的设置版本为 5，首次启动会加入自动校时、RTC 漂移补偿和新的省电默认值。确认新版能够从 KUAL 正常启动后，再删除旧的 `/mnt/us/extensions/kclock`，以免菜单中同时出现两个入口。

## 时钟运行时的实体键

| 实体键 | 功能 | Kindle 4 键码 |
|---|---|---:|
| 左侧翻上一页 | 上一个屏幕方向 | 193 |
| 左侧翻下一页 | 下一个屏幕方向 | 104 |
| 右侧翻上一页 | 切换浅色/深色 | 109 |
| 五向键确认 | 切换 12/24 小时制 | 194 |
| 键盘键 | 立即联网校时 | 29 |
| 菜单键 | 显示/关闭快捷键说明 | 139 |
| 返回键 | 清屏并强制完整重画 | 158 |
| Home | 退出时钟 | 102 |

方向键和右侧翻下一页键暂未分配功能。

## 刷新方式

1. 启动时先执行 SNTP 校时并关闭 Wi-Fi，然后启动常驻 LuaJIT；FIFO 完成 `PING/PONG` 后才启用常驻路径。
2. 生成并验证当前完整 PNG；成功后停止 Kindle framework，清屏并显示首帧。
3. 常驻渲染器提前比较当前分钟和下一分钟，只组装变化数字的 BB8 区域并保存在内存中。
4. 普通分钟将该区域复制进 `/dev/fb0`，再调用 Kindle 4 eInkFB 局刷 ioctl；`09→10` 等进位更新两个数字。
5. 启动、整点、设置或说明变化、成功校时、返回键和局刷回退仍生成完整 PNG，并通过 `eips` 显示。
6. 启动或实体键后保持清醒 15 秒；之后在下一分钟缓存准备完成时进入 RTC Suspend，计划在边界前 3 秒唤醒。
7. 唤醒后的最后一秒使用 `/proc/uptime` 记录百分之一秒调度数据；局刷采用固定 800 ms 估计，整屏采用固定 1400 ms 估计。
8. eInkFB ioctl 可能在物理波形结束前返回，因此测得耗时只写日志，不用于自动修改刷新参数。
9. 每个整点完整刷新后等待 25 秒再读取一次电量；自动校时到期时会并行完成联网和 SNTP，其他分钟沿用该电量。
10. Home 退出后停止后台任务、取消 RTC、恢复 Wi-Fi 原状态、休眠策略和 Kindle framework。

这里的“重新启动 framework”只是恢复 Kindle 图形界面，不是重启整台设备。

## 配置

配置文件位于 `kfc/settings.conf`：

```sh
SETTINGS_VERSION=11
ORIENTATION=landscape_left
HOUR_MODE=24
THEME=dark
TIMEZONE=CST-8
TIME_SYNC_TIMEOUT=26
NTP_SERVERS="ntp1.aliyun.com ntp2.aliyun.com ntp.aliyun.com"
AUTO_TIME_SYNC_INTERVAL_HOURS=2
AUTO_TIME_CHECK_HOURLY=0
RTC_DRIFT_COMPENSATION_PPM=5400
AUTO_DRIFT_CALIBRATION=1
IDLE_SUSPEND_SECONDS=15
RTC_WAKE_LEAD_SECONDS=2
PARTIAL_REFRESH_DURATION_MS=600
FULL_REFRESH_DURATION_MS=1400
BATTERY_REFRESH_SETTLE_SECONDS=0
DEBUG_LOG=0
LOG_MAX_BYTES=4194304
```

可用值：

- `ORIENTATION`：`portrait`、`portrait_down`、`landscape_right`、`landscape_left`
- `HOUR_MODE`：`12` 或 `24`
- `THEME`：`light` 或 `dark`
- `TIMEZONE`：POSIX TZ 字符串；中国标准时间使用 `CST-8`
- `TIME_SYNC_TIMEOUT`：手动校时等待 Wi-Fi 联网的最长秒数，允许 10–180
- `NTP_SERVERS`：NTP 服务器列表，默认使用三个阿里云公网地址
- `AUTO_TIME_SYNC_INTERVAL_HOURS`：距离上次成功校时至少经过多少小时才再次自动校时；`0` 禁用，允许 0–72
- `AUTO_TIME_CHECK_HOURLY`：`1` 在未执行自动校时的整点被动检测 NTP 偏差；不会设置系统时间
- `RTC_DRIFT_COMPENSATION_PPM`：休眠恢复后的系统时钟基准漂移初始估计，默认 5400，`0` 禁用所有漂移补偿
- `AUTO_DRIFT_CALIBRATION`：`1` 启用基于整点 NTP 实测偏差的闭环自适应晶振漂移校准（支持正向与负向漂移自适应追踪）；`0` 仅使用静态基准估计
- `IDLE_SUSPEND_SECONDS`：最后一次实体键后保持清醒的秒数，默认 15，允许 5–3600
- `RTC_WAKE_LEAD_SECONDS`：分钟边界前提前唤醒的秒数，默认 2，允许 1–10
- `PARTIAL_REFRESH_DURATION_MS`：普通分钟刷新预计可见耗时，默认 600 毫秒，允许 100–5000
- `FULL_REFRESH_DURATION_MS`：整点清屏重画预计可见耗时，默认 1400 毫秒，允许 100–5000
- `BATTERY_REFRESH_SETTLE_SECONDS`：整点全刷后等待电量计稳定的秒数，默认 0（使用全刷前静置开路电压采样），允许 0–50
- `DEBUG_LOG`：`1` 记录详细的渲染、RTC 和调度信息；默认 `0`
- `LOG_MAX_BYTES`：`kfc.log` 最大字节数，默认 4194304

POSIX TZ 的正负号与常见 UTC 写法相反。例如 UTC+8 写作 `CST-8`。

## 更换字体

默认字体文件是：

```text
kfc/fonts/DouyinSansBold.ttf
```

可以用另一份 TTF 替换它，但必须保持相同文件名；新字体需要覆盖日期中使用的中文字符。若要修改文件名，请同步修改 `src/render.lua` 中的 `font_path`。

项目附带的抖音美好体来自 [ByteDance Fonts](https://github.com/bytedance/fonts)，按 SIL Open Font License 1.1 分发；许可证见 `kfc/fonts/OFL.txt`。

## 目录结构

```text
kindle4-flip-clock/
├─ kfc/                    # 可直接复制到 Kindle/extensions
│  ├─ config.xml           # KUAL 扩展元数据
│  ├─ menu.json            # KUAL 菜单
│  ├─ settings.conf        # 默认设置
│  ├─ fonts/
│  │  ├─ DouyinSansBold.ttf
│  │  └─ OFL.txt
│  ├─ logs/                # 启动与运行日志，首次启动时创建
│  └─ src/
│     ├─ start.sh          # 生命周期、时间刷新和实体键事件
│     ├─ time_sync.sh      # Wi-Fi 与 NTP 客户端调度
│     ├─ sntp.lua          # KOReader LuaSocket SNTP 客户端
│     ├─ render.lua        # 一次性完整 PNG 渲染入口
│     ├─ render_server.lua # 常驻 FIFO 渲染服务
│     ├─ clock_renderer.lua # 完整画面、数字缓存和局刷实现
│     └─ lunar.lua         # 公历转农历
├─ tests/
│  └─ test_refresh_timing.sh
├─ docs/
├─ CHANGELOG.md
├─ CONTRIBUTING.md
├─ LICENSE
└─ NOTICE.md
```

## 日志与故障排查

### 启动后立刻返回 KUAL

检查：

```text
/mnt/us/extensions/kfc/logs/launcher.log
/mnt/us/extensions/kfc/logs/kfc.log
```

常见原因是 KOReader 不在 `/mnt/us/koreader`，或字体文件缺失。校时失败不会阻止时钟离线运行；上述日志会记录 Wi-Fi、客户端和服务器的尝试结果。

正常情况下 `kfc.log` 约每分钟一条摘要，最大 512 KiB；新一轮启动会把上一轮保留为 `kfc.log.1`。需要诊断时可暂时把 `DEBUG_LOG` 改为 `1`。

### 白屏

当前版本会在停止 framework 前验证首帧，因此普通渲染错误不应再留下白屏。如果出现残影可按返回键强制全刷；如需退出则按 Home，并查看上述日志。

### 菜单中看不到扩展

确认目录不是多套了一层：

```text
正确：extensions/kfc/menu.json
错误：extensions/kfc/kfc/menu.json
```

退出并重新打开 KUAL，让动态菜单重新载入。

### 按键不匹配

公开版使用 Kindle 4 Non-Touch 的固定键码。若在其他 Kindle 型号上移植，需要修改 `src/start.sh` 的 `watch_keys()` 键码映射，并重新适配画布尺寸与旋转。

## 卸载

退出时钟后，通过 USB 删除：

```text
/mnt/us/extensions/kfc
```

本扩展不会修改 Kindle 系统分区；越狱、KUAL 和 KOReader 需要分别按各自文档卸载。

## 已知限制

- 目前只针对 Kindle 4 Non-Touch 的 600×800 屏幕与实体键码。
- RTC 低功耗和相位调度依赖 Kindle 4 的 `/sys/devices/platform/mxc_rtc.0/wakeup_enable` 与同目录下的 `rtc_pmic_epoch_time`；不可用时会保持清醒并使用系统时间继续更新。
- 电量估算优先采用 `gasgauge-info -v` / sysfs 物理电压结合实机放电曲线插值计算，异常时降级至 `gasgauge-info -c` 库仑计；其他 Kindle 型号的电压节点和放电曲线可能不同。
- 农历换算支持 1900–2100 年。
- 没有秒数，也没有逐秒刷新；这是为墨水屏残影、性能和功耗做出的选择。
- 没有翻页过渡动画，分钟变化时直接显示新时间。
- Kindle 4 的休眠恢复可能让系统时钟逐渐走快；长时间无人值守时仍建议定期手动 SNTP 校时。
- eInkFB 局刷 ioctl 的返回表示请求已经提交，不等同于肉眼可见的墨水波形结束。
- 手动校时如果正好跨越整分钟边界，可能先触发一次完整回退刷新；校时完成后的重新锚定会恢复正确画面。
- Kindle 系统找不到亚秒 `usleep` 时会退化为整数秒等待，刷新提交可能晚于计划；详细偏移可从 `kfc.log` 判断。

## 开发与发布

Shell 脚本以 Kindle 4 的 BusyBox `/bin/sh` 为目标。提交前至少检查：

```sh
sh -n kfc/src/start.sh
sh tests/test_refresh_timing.sh
```

制作 Release 时，应让 ZIP 解压后直接得到 `kfc/` 文件夹。不要把设备运行时的 `/tmp/kfc` 文件或 `kfc/logs` 放入发布包。

手动发布前应同步更新 `README.md`、`README_EN.md`、`CHANGELOG.md`、`kfc/README.txt` 和 `kfc/config.xml` 中的版本号。然后从仓库根目录打包 `kfc/`，在 GitHub Releases 页面创建同版本的 `vX.Y.Z` Tag，并上传 ZIP。

## 致谢与许可

- 项目灵感来自 [LaisRast/kclock](https://github.com/LaisRast/kclock)。公开版已移除原项目的 SVG、`rsvg-convert`、`pngcrush` 及其动态库，改用新的 Lua/KOReader 渲染实现。
- 图形运行时由 [KOReader](https://github.com/koreader/koreader) 提供，本仓库不重新分发 KOReader。
- 抖音美好体来自 [ByteDance Fonts](https://github.com/bytedance/fonts)，使用 SIL Open Font License 1.1。

除字体外，本仓库代码使用 [MIT License](LICENSE)。字体仍受其独立的 [OFL-1.1](kfc/fonts/OFL.txt) 约束。详见 [NOTICE.md](NOTICE.md)。

使用越狱和第三方扩展存在风险，请自行确认设备型号并保留备份。
