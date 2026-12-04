# Battle Advanced 0.7.2 → FireRed AIPRO 0.2.0

本次输入是用户提供的 `PokemonBattleAdvanced-0.7.2-android-release.apk` 和 `PokemonBattleAdvanced-0.7.2-macos.dmg`，不是 7.2。安装包原件保留，未修改。

## 恢复结果

使用 GDRE Tools 2.7.4 分别恢复 APK 和 DMG 内的 Godot PCK：

- Android：`PokemonBattleAdvanced-0.7.2/recovered-android/`
- macOS：`PokemonBattleAdvanced-0.7.2/recovered-macos/`
- 两端各成功反编译 560 个脚本，没有脚本反编译失败。除插件外的游戏目录各含 515 个 GDScript、287 个 JSON 和 380 个场景；对应文件逐字节相同。
- APK 提取 24,127 个文件；macOS 提取 24,123 个文件。
- macOS 有一个 GLTF 转换失败：奖品轮盘的动画轨道 `prize-wheel/rotate-z`。Android 另有两个原生扩展库恢复失败。AIPRO 保留原有对应资产和扩展，不用这些失败结果覆盖现有文件。
- 安装包和完整恢复工程留在本地，并由 `.gitignore` 排除。包体 SHA-256、两端比较和新增文件清单见 [恢复清单](upstream-0.7.2-inventory.json)。原始恢复日志为各目录下的 `gdre_export.log`。

这是一份从发布包恢复的可读工程，不包含原作者未打包的注释、开发历史或原生引擎源代码。

## 游戏升级

接入 0.7.2 的地图、室内清单、训练家、道具、遭遇和剧情及其所需接口，包括：

- 冠军之路多层洞窟、怪力推石、压板、落石和通路状态。
- 石英高原商店、联盟大厅、竞技场、向导与车票，以及常青市往返列车。
- 十六人、四轮淘汰的联盟锦标赛；首冠对手青绿、后续冠军对手、奖金、名人堂和赛程状态。
- 发电厂电力面板、开关顺序、闸门与外围闪电鸟事件。
- 水上战斗教学、改名师、城镇地图与已访问地点快速旅行。
- 月见山引导、华蓝海角、船舱救援等新版剧情调整，以及战斗、特性、道具与伙伴直接控制的配套逻辑。

主角、宝可梦、跟随、坐骑、自行车、训练家、剧情淡入淡出和现有菜单继续使用 AIPRO 3D 模型。新增联盟参赛者复用男女精英训练家模型，新 NPC 复用现有角色风格；新增名人堂使用同一套 3D 宝可梦预览。原有模型文件没有被上游模型覆盖。石英商店沿用现有场景材质和建筑配色，大厅与竞技场补充柔和的人物照明。

新增主要剧情、联盟规则、机关提示和界面已有独立中文目录 `project/data/i18n/zh_CN_upstream_072.json`。上游新增的大量可选 NPC、训练家闲聊和少量动态文案仍可能显示英文。字体保持 Noto Sans SC，同一家族的字形子集覆盖项目中文目录。

### 存档和网络

继续使用原有 AIPRO 存档路径、三个槽位及 `save_schema=1`，不重置进度。保留 TagAI 登录、网页恢复检查点、联机交换、梦幻卡牌身份及交易限制。新增剧情旗标和联盟记录随原有 flags 保存，PP 提升次数也会序列化。

离线联盟赛完整可用。联网大师杯、全球排名与名人堂上传需要适配 AIPRO 自己的联盟服务；本次没有该服务，`LeagueNet.request` 默认关闭，通过 `aipro/league_online_enabled` 控制。相应接待处保留无法联网的明确反馈，不向上游服务器上传队伍。

## 试玩

运行 `npm run dev`，或双击根目录的 `浏览器试玩.command`。

- [冠军之路](http://127.0.0.1:8770/?preview=victory)
- [石英高原](http://127.0.0.1:8770/?preview=indigo)
- [联盟报名大厅](http://127.0.0.1:8770/?preview=tournament)
- [联盟决赛](http://127.0.0.1:8770/?preview=league_final)
- [发电厂](http://127.0.0.1:8770/?preview=plant)

直达入口使用预设队伍，禁用存档。正常游玩沿用原有进度门槛。键盘 `E` 可直接控制伙伴；触屏增加“控制”和“骑乘”按钮，以便操作新机关。

## 验证

本地已通过 588 项升级检查、原有三槽存档与异色模型检查、联盟决赛到名人堂流程、开场到领取图鉴流程、中文字体与触屏检查，以及 14 项 Node 测试。联盟演出的主角检查为 8,581 帧、零精灵图回退；开场为 14,547 帧、零回退。

使用 Godot 4.7.1。检查脚本位于 `verification/`：

- `upstream_072.gd`：全游戏脚本可编译、旧存档兼容、卡牌身份和 PP 序列化、四轮晋级、首冠/重复挑战对手、怪力条件、联盟角色 3D 映射及中文格式化；588 项检查。
- `league_story_072.gd`：实际运行决赛、颁奖、3D 名人堂及返回接待大厅，验证奖金和记录；战斗用确定性伤害推进。
- `interior_rooms.gd`：加载并初始化 334 个室内场景。Godot dummy 渲染器存在材质/纹理诊断及退出时资源清理告警；不代表已完成所有区域的逐帧视觉验收。
- `story_continuity.gd`：实际经过大木拦路、选择初始宝可梦、劲敌战、取包裹与返回研究所；已为新教学的选择对话及额外行程时间调整测试。
- `mobile_controls.gd`：中文目录字形覆盖、触屏提示、移动及技能按钮；适配新增的轻扫/短按识别等待。
- `visual_072.gd`：用正常渲染器生成联盟大厅、冠军之路和发电厂截图。
- 原有 `upstream_054.gd` 检查三槽存档、异色模型和旧训练家模型继续适用。
- Worker、资源加载、梦幻、移动音频与分包的 Node 测试继续适用。

例：

```sh
~/Applications/Godot.app/Contents/MacOS/Godot --headless --path project --script ../verification/upstream_072.gd
~/Applications/Godot.app/Contents/MacOS/Godot --headless --path project --script ../verification/league_story_072.gd
node --test server/worker.test.mjs server/game-loader.test.mjs server/mew.test.mjs server/mobile-audio.test.mjs server/mobile-pack.test.mjs
```

中文字库来源：[Google Fonts Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc)，沿用项目中的 OFL 授权。安装 `fonttools` 后，可用 `python art/build_chinese_font.py --source /path/to/NotoSansSC.ttf` 重新生成字形子集。
