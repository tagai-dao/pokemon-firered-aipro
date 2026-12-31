# 本机 Web 与 Studio 同步复查

## 同步远程改动后的复测

[PR #79 合并前记录](local-sync/merge.json)针对游戏提交 `66c0f0d4`，基于 `c5fbbed8`。下文的旧版对照和 69 项服务测试来自此前的本机工作区，不能代表 PR 的实际提交范围。

从 Git 暂存快照检出隔离副本，复用 Godot 导入缓存，重新导入后核对正式入口。176 个场景模型和 151 种腕表伙伴通过。保留远程 Moments 上报和本地初始伙伴提示翻译。17 组 Godot 回归、6 项 Python 测试、48 项离线 Node 测试和 SQLite 迁移检查通过。账号、交易后端与生产发布配置没有进入本次改动。未连接生产服务。

隔离构建的 Web 主包为 971,834,171 字节，Studio 下载块合计 955,954,167 字节。两端核对了 28,323 个资源条目、60 张地图和 66 份植被数据。未挂载测试脚本的 Web 桌面入口和 Studio 模拟触屏入口均从开场进入真新镇。本轮没有重测所有历史机位，未做真机或外网验收。源文件与测试记录纳入版本控制，编译产物留在版本库之外。请用下方独立目录构建命令检验新导出。`check_local.py` 及 `release_checks.py --verify` 依赖特定的本地安装快照。

## 同步前的安装记录

2026-12-31 · Godot 4.7.1 · Apple M1 · 仅限本机

本机正式项目、`web`、`dist-preview`、`dist` 和 `dist-streamed-0.2.18` 已核对。后面三个是相同的 Studio 成品。重新从本机 Web 生成 Studio 后，484 个文件逐一比对一致。旧版四个目录保存在 `~/Library/Application Support/FireRed-AIPRO/Local-build-backups/before-stability-20261231`。

**线上保留原版，发布仍拦截。** 本地 Worker 清单仍指向旧资源，不能直接部署这批文件。未连接生产服务，未改生产配置或用户存档。真机、外网、长时间联机及公开发行授权仍待核实。发布前需用户确认。

## 三项独立回归

三名 agent 各负责一项。在本机 Chromium WebGL 中，诊断脚本只挂到临时测试入口，实际加载成品的游戏脚本和资源。另用未挂测试脚本的正式入口从开场、选档、欢迎画面走到真新镇。桌面 Web 和模拟触屏 Studio 均到达并通过画面检查。没有用系统键盘、鼠标或改输入法。

| 项目 | Web | Studio | 实际检查 |
| --- | --- | --- | --- |
| 战斗 | 3 组通过 | 3 组通过 | 每版 89 项电击断言、10 项中断断言，另检查暂停、逃跑和换人。两种电击分别覆盖命中、移动、闪避、暂停、离场和转向。未见电弧或伤害残留、重复出场或战斗不结束。 |
| 家门口跑到 1 号道路并折返 | 7/7，碰撞提前 1,534 ms | 7/7，碰撞提前 1,443 ms | 两边在边界都等了 0 帧。起跑到跨界用时各 2,059 和 2,469 ms。 |
| 延迟加载后再放行 | 13/13，模拟资源未就绪 | 14/14，实拦本机分包请求 | 旧 Studio 延迟时越过 z=-19.5 到 -28.21，提前切图。新版停在 -18.875，保持真新镇，可以回头，菜单锁有效，就绪后按住跑步自动继续。另测碰撞推迟、坐标传送。 |
| 新旧模型切换 | 180 个组合通过 | 180 个组合通过 | 10 名人物或伙伴 × 2 档画质 × 9 个距离，检查实际网格、蒙皮、材质、表情通道、回退精灵。未对所有角色逐一动态跑完全部组合。 |

Studio 额外延迟皮卡丘分包，实等 17 帧、308 ms。其间关闭、替换、淡出到 0 或 40% 后，迟到的模型未覆盖新状态。另核对遮挡、受击闪光和恢复显示。20 对远近景读回图的透明度一致，14 对像素相同，另外 6 对的前景 RGB 平均绝对差最大为 1.182/255。

### 尚可感知的停顿

首次出门第二步的最大帧间隔为 Web 210 ms、Studio 282 ms。追踪显示 WebGL 查询着色器编译和程序链接结果分别占用约 157 和 161 ms。当前已有 8×8 俯视预热和黑屏绘制，没证据证明再延长黑屏可改善整体体验，本轮保留现有预热。试验采用 640×360、固定 24 步和性能追踪，不能推算真机帧率。

人为延迟的首次 Web 试验记录到 6,037 ms 长帧，根因未完全确定。独立重跑已安装的 Web 后最长 750 ms，放行至碰撞就绪 1,272 ms。Studio 初次拦截请求 2,292 ms，放行后最长帧 1,066 ms。用仓库测试脚本再次拦截 1,998 ms，放行后最长帧 751 ms，碰撞在 1,406 ms 后就绪，1,550 ms 后越界。两端复测都恢复操作。边界保护生效，极端延迟时仍会卡顿。

## 包体精简

下表按文件长度计，目录数字包括加载器等文件，不计历史备份、工程源文件和其他镜像。Studio 的初始下载与世界分包分开计算。

| 对象 | 原字节数 | 新字节数 | 减少 |
| --- | ---: | ---: | ---: |
| Web 主资源包 | 1,272,452,784 | 971,833,019 | 23.6% |
| Web 完整目录 | 1,312,635,342 | 1,012,015,576 | 22.9% |
| Studio 所有下载块 | 1,181,800,480 | 955,952,313 | 19.1% |
| Studio 完整目录 | 1,182,732,022 | 956,881,025 | 19.1% |
| Studio 首批引擎与启动包 | 53,682,546 | 53,565,986 | 0.2% |
| Studio 世界包 | 219,728,469 | 212,285,078 | 3.4% |

按十进制算，Web 完整目录仍比 1 GB 多约 12 MB。两个版本的完整目录都低于 1 GiB。总包缩减比例不能当作首次启动加速比例。

- 同一个 PCK 内仅在长度、摘要及实际字节都一致时共享存储。压实前后 28,323 个逻辑条目逐个比对相同，保留贴图路径、旧模型回退、分包依赖与 13,256 个 UID 映射。未额外降低纹理质量或删去可用模型。
- 66 份植被数据从 91,038,955 字节降到 20,827,553 字节。旧 JSON 仍可读取，保留桌面密度和原移动端每五项取一项的规则。60 张地图和全部两档植被数据已与项目重比。真新镇和 1 号道路分别放置了 11,684 与 45,741 个植被实例。
- 逐项核对上一轮的 12 个脚本和此次植被读取脚本。挂载核验涵盖 176 项场景资源、74 项人物资源、151 种伙伴与 214 项细节资源等。Studio 共 463 个包、472 个下载块。不同设备共用的 33 个重复条目保留在对应的独立分包中，方便分别加载。
- 6 项导出与启动单元测试、69 项本地服务测试和 4 组离线双账号与存档检查通过。测试覆盖交易、冲突重试和读写往返，不代表外网联机已通过。

## 本机验证

从仓库根目录运行。重新导出使用独立空目录，不覆盖本机成品。

```sh
./浏览器试玩.command --check
./Studio分包试玩.command --check
python3 -B art/coast/check_local.py
python3 -B art/coast/release_checks.py --verify docs/coast/local-sync/offline.json
python3 -B server/local_preview_test.py
python3 -B server/native-split.test.py
```

在已配置 Playwright 和 Chromium 的环境可重跑 Studio 的真实请求延迟检查。验证进程禁用外部请求，使用无窗口浏览器。

```sh
scratch=$(mktemp -d)
AIPRO_QA_METAL=1 node art/coast/offscreen.cjs dist-preview "$scratch/run" sprint_stream 24 --delay-http --compressed-foliage --p1
python3 -B server/export-web.py "$scratch/web" --standalone
node server/prepare-native.mjs "$scratch/web" "$scratch/studio"
python3 -B art/coast/local_sync.py --stage "$scratch/web" "$scratch/studio" "$scratch/builds.json"
```

[成品指纹](local-sync/builds.json) · [包体与脚本变化](local-sync/delta.json) · [战斗复测](local-sync/battle.json) · [地图旧版对照与复测](local-sync/sprint.json) · [Web 模型](local-sync/models-web.txt) · [Studio 模型](local-sync/models-studio.txt) · [模型像素差](local-sync/model-pixels.txt) · [离线记录](local-sync/offline.json)

[Web 正式入口画面](local-sync/web.png) · [Studio 模拟触控画面](local-sync/studio.png) · [Web 启动记录](local-sync/launch-web.json) · [Studio 启动记录](local-sync/launch-studio.json)
