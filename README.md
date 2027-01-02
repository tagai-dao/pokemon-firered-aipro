# Pokémon FireRed AIPRO · 场景重制开发版

当前本机版本为 **v0.2.26**。可从[正式游戏](正式游戏.command)、[完整 Web](浏览器试玩.command) 或 [Studio 分包](Studio分包试玩.command) 进入已构建的本机游戏。构建输出不纳入版本控制。

- [v0.2.26 Web 与 Studio 构建核验、重复上传拦截测试](docs/coast/local-sync/0.2.26/README.md)
- [v0.2.21 账号、交易、PvP、高光和场景切换验收](docs/coast/local-sync/0.2.21/README.md)
- [v0.2.23 浏览器性能与恢复测试](docs/coast/local-sync/0.2.23/README.md)
- [v0.2.22 伙伴显示及 Web 与 Studio 验收](docs/coast/local-sync/0.2.22/README.md) · [151 种模型头像](docs/coast/local-sync/0.2.22/kanto.png)

## 版本沿革

早期的本地重制版 **v0.2.0**，已接入冠军之路推石机关、石英高原、往返列车、16 人联盟赛及名人堂、发电厂电力机关、水上教学和城镇地图。角色、宝可梦、跟随、对战和新增名人堂沿用 AIPRO 的 3D 模型；新 NPC 复用同风格角色。旧三槽存档继续使用原路径和格式。恢复记录、范围和验证见 [0.7.2 升级说明](docs/upstream-0.7.2.md)。

v0.1.1 曾加入 23 号道路、联盟关卡、常青市和尼比市的新住宅、六名训练家、三个存档槽、异色宝可梦和第二套招式配置。v0.1.0 的单槽存档在第一个槽位读取。

[正常启动](http://127.0.0.1:8770/play/) · [大木博士拦路](http://127.0.0.1:8770/play/?preview=oak) · [真新镇](http://127.0.0.1:8770/play/?preview=pallet) · [1 号道路](http://127.0.0.1:8770/play/?preview=route1) · [常青市](http://127.0.0.1:8770/play/?preview=viridian) · [快龙飞行](http://127.0.0.1:8770/play/?preview=flight) · [19 号道路渡水](http://127.0.0.1:8770/play/?preview=surf) · [华蓝道馆](http://127.0.0.1:8770/play/?preview=gym) · [月见山救援](http://127.0.0.1:8770/play/?preview=moon) · [正辉海角](http://127.0.0.1:8770/play/?preview=cape) · [玉虹游戏城](http://127.0.0.1:8770/play/?preview=celadon) · [紫苑宝可梦塔](http://127.0.0.1:8770/play/?preview=tower) · [红莲研究所](http://127.0.0.1:8770/play/?preview=cinnabar) · [希鲁夫终局](http://127.0.0.1:8770/play/?preview=finale) · [常青决战](http://127.0.0.1:8770/play/?preview=showdown) · [3D 进化](http://127.0.0.1:8770/play/?preview=evolution) · [17 号道路骑行者](http://127.0.0.1:8770/play/?preview=cycling) · [联盟大门](http://127.0.0.1:8770/play/?preview=league) · [冠军之路](http://127.0.0.1:8770/play/?preview=victory) · [石英高原](http://127.0.0.1:8770/play/?preview=indigo) · [联盟报名](http://127.0.0.1:8770/play/?preview=tournament) · [联盟决赛](http://127.0.0.1:8770/play/?preview=league_final) · [发电厂](http://127.0.0.1:8770/play/?preview=plant)

浏览器使用方向键移动，Shift 奔跑，S 互动。战斗中用 Q/W/E/R 出招。渡水入口按 ↓ 入海。「大木博士拦路」会把主角放在原触发区前，按 ↑ 触发，再按 S 推进对话。各直达入口禁用存档，使用预设队伍和场景。服务停机后可双击「浏览器试玩.command」。

## 当前改造

- 真新镇、1 号道路和常青市使用按原物体尺寸和坐标匹配的新建筑、树木、灌木、部分石块和花丛，以及低机位镜头。原碰撞体和出入口由 原工程生成。地表、土路、悬崖和草丛已换成新的表现方式。
- 早期常见 NPC、大木博士和劲敌有 Blender 模型，绑定原朝向和移动。研究所地板与墙面已调整。门点、人物事件、原家具位置继续使用原版定义。
- 普通玩法、对话文案、经济、地图数据、遭遇、招式、捕捉和存档逻辑沿用原工程。开发版使用独立本地存档路径。
- 共享的户外构建器为其余分区替换相应树、灌木、石块、花和森林冠层，室内共享材质覆盖瓷砖、木地板、石材、金属与部分墙面。其他区域的大型建筑、装饰和房间仍需逐场景核对。
- 宝可梦根据原图鉴和显示数据重新缩放。波波、烈雀和小拉达额外补偿源模型导入尺寸。玩家队伍使用重制版原本的 1 倍大小。跟随、换场和战斗出球使用同一套比例，骑手座点和名牌随显示高度调整，原碰撞和战斗判定沿用基线。
- 水面采用连续波形和岸边泡沫，水上移动生成世界坐标尾流，入水溅起立体水滴。道馆采用场内照明、场角标记与侧向镜头，八位馆主有 Blender 角色模型。菜单的共用面板、字形、地点栏、按键提示和部分战斗 HUD 已改版，专用页面、图标和部分 NPC 仍保留原版资源。
- 剧情锁定操作期间，男孩和女孩保持 3D。研究所入场重新生成主角时也会立即使用模型。开场的梦幻绕飞改用 3D 模型，自行车也使用 3D 车体和骑手。
- 常见住宅、宝可梦中心和商店的 3D 外观另外覆盖 17 个区域的 51 栋建筑，沿用原地图的碰撞和门点。八座道馆现在有按城市配色的 3D 外观。特色地标、其余室内陈设、专用界面和部分 NPC 仍需逐一改造。

- 大木研究所的书架、实验桌、电脑桌和设备换用立体网格。捕虫少年、火箭队、护士、工人、通灵师和正辉使用 Blender 模型。图鉴为已捕获的宝可梦提供 3D 预览，未捕获条目沿用原有显示规则。

- 新外观覆盖尼比博物馆、宝可梦塔、希鲁夫公司、玉虹百货、对战塔、两个宝可梦发烧友俱乐部、华蓝自行车店和正辉海边小屋。室内新增书柜、木桌和月见山囚笼网格。超梦逃离过场及海角的小霞使用 3D 模型，宝可梦详情页复用图鉴的 3D 预览。

- 后续外观加入玉虹游戏城、奖品兑换处、旅馆、玉虹大厦、浅红狩猎区入口、格斗道场等地标，并覆盖一批商铺。室内新增游戏机、培养槽与座椅网格。队伍菜单的当前选中卡片显示 3D 模型，其他卡片沿用图标或精灵图。

- 红莲研究所及其他使用相同资产的房间更新了服务器机柜、实验桌、桌台和沙发。希鲁夫终局的三只传说宝可梦、火箭队指挥团及同行角色使用 3D 模型。宝可梦盒子的详情栏加入了 3D 模型预览。

- 进化过场用前后两种形态的 3D 模型，沿用原来的节拍、取消窗口和完成提示。宝可梦塔、火箭队基地、正辉海角和希鲁夫的部分淡入淡出现在会同步隐藏或显示 3D 模型。
- 道路上的骑车训练家和游泳训练家有独立的 Blender 模型。关卡门楼和反向建筑按原模型朝向重建外观。联盟大门在 22 号道路西端，可进入关卡室内。0.2.0 已补齐冠军之路、石英高原和四轮联盟淘汰赛；这是十六人锦标赛流程。
- 共享室内资产新增电脑终端、盆栽、宝可梦塔墓碑与月见山岩块。大木博士开场、初始宝可梦卡、训练家卡、联机交换演出和有对应模型的对战开场加入 3D 主体。

## 复测

TagClaw 右侧预览使用根目录的 `npm run dev`。它读取 `dist-preview/`。改动游戏后可用 `npm run build:preview` 重新构建本机预览，依赖 Godot 4.7.1 和同版本的 Web 导出模板。项目已指定本机 Studio 包时，`npm run build` 校验 `dist/` 与该目录的一致性。如果 Godot 不在 PATH 或 macOS 的 Applications 目录，可以把 `GODOT` 设为其可执行文件的路径。

`verification/interior_rooms.gd` 逐个加载 334 个室内场景文件并执行场景初始化。`verification/remaster_assets.gd` 另有进化两种形态、骑车及游泳模型、训练家卡和联盟门的专项检查。

导入和浏览器导出使用 Godot 4.7.1。可用 `godot --headless --path project --editor --import` 与 `godot --headless --path project --export-release 'Web Local'`。测试 `verification/route1.gd` 对照固定波波遭遇，`verification/pallet_lab.gd` 复测原版研究所门点，`verification/remaster_flow.gd` 复测拉普拉斯尾流和华蓝道馆开战。用 `verification/checkpoint_parity.gd` 分别运行原版和重制版，已核对 17 个检查点的位置、队伍、背包、金钱和剧情旗标。`verification/story_continuity.gd` 会实际经过拦路触发区，再连续走到领取图鉴。通过 `-- red models` 或 `-- green models` 逐帧检查主角，原版运行时省略 `models`。追加 `route3` 会继续实走 2 号道路、常青森林南北门和尼比市，完成道馆两场战斗并走到 3 号道路。测试跳过沿途可选训练家战，使用原版调试接口控制战斗。男女主角和基线均已通过。`verification/night_prologue.gd` 单独验证梦幻绕飞和卧室换场。`verification/remaster_assets.gd` 验证研究所陈设、道馆外观、角色模型和图鉴预览。用 Blender 后台运行 `blender -b --python art/build_characters.py` 可重建训练家和 NPC 模型。

`verification/moon_to_cerulean.gd` 从月见山救援检查点开始，在同一份游戏状态下验证化石奖励、华蓝市劲敌、海角暴鲤龙和船票、华蓝道馆、圣安奴号货舱救援、超梦逃离及枯叶道馆。测试用场景跳转连接部分路段，用确定性的伤害推进战斗。追加 `celadon` 会用同一份状态继续完成玉虹游戏城开门、火箭队基地的雅典娜战、莉佳道馆、紫苑宝可梦塔、富士老人救援和浅红道馆。追加 `finale` 继续验证红莲研究所、夏伯、金黄市开放、娜姿、希鲁夫三把钥匙、希鲁夫 11 楼终局及坂木战。验收用场景跳转连接部分路段，核对行政电梯的三把钥匙后从 11 楼入口开始演出。0.2.0 的联盟门按徽章条件开放，后续通过冠军之路前往石英高原。

地图对齐方法参考 [FireRed Remake and Remaster 的实现记录](https://github.com/benpushkarev-commits/FireRed-remake-and-remaster/blob/main/docs/STATE.md)。关东宝可梦模型沿用上一版的 [Pokémon 3D API 资源](https://github.com/Pokemon-3D-api/assets/tree/429de1288cea0d43f5b4f56305d2276e94239d65/models/opt/regular)。

男女主角、大木博士、劲敌青绿、小刚、小霞和乔伊护士的人物模型在 Blender 中重建，保留游戏原有的动作接口。模型源文件位于 `art/`，成品 GLB 位于 `project/assets/aipro_3d/`。造型参考 [《Pokémon: Let’s Go, Pikachu! / Eevee!》人物预览](https://models.spriters-resource.com/nintendo_switch/pokemonletsgopikachueevee/)。

## TagAI 网页版

`https://pokemon.tagai.fun` 由 `server/wrangler.toml` 对应的 Cloudflare Worker 提供。AIPRO 小镇链接和直接访问都先显示网页标题画面，完成菜单操作和登录后才加载 Godot 游戏。按 S 或点击启动游戏后检查会话。未登录的玩家使用 X 或邮箱登录 TagAI，首次注册需要完成钱包绑定。首页设置和游戏设置都可以退出游戏账号。背包中的钱包可查看 BNB、$AIPRO、AIPRO NFT 和收藏卡，卡片支持分页查看。TagAI 负责 X 或邮箱登录，并通过 `POST /auth/pokemonIdentity` 核对 TagAI 会话和 Privy 身份。授权码只能由发起登录的浏览器兑换一次，游戏站为该浏览器签发自己的会话 Cookie。浏览器存档按游戏账户标识存放；已登录的网页版可从「其他存档」管理三个槽。

发布顺序：

1. 发布 `tiptag-api` 的 `bsc` 分支并验证 `POST /auth/pokemonIdentity` 已由生产服务处理。无会话时应返回认证错误。
2. 发布 `tagai-ui` 的 `main`，确认 `https://tagai.fun/pokemon-login.html` 加载登录交接页面。
3. 使用 Godot 4.7.1 运行 `python3 server/export-web.py <导出目录> --godot <Godot 路径>`。脚本在临时工程中压缩训练家贴图、排除宣传素材，不改动原始资源。运行 `node server/prepare-build.mjs <导出目录> <资源版本>`，并把 `server/wrangler.toml` 的 `ASSET_PREFIX` 设为同一个版本。新版浏览器先下载 Godot 和开场包，后台加载共享资源。游戏按出生点或存档位置挂载区域场景，并按需加载相邻地图、模型和音乐。资源以最多 1 MiB 的原始数据分块，使用内容哈希作为下载地址，更新版本时可复用相同分块。请使用新的空导出目录，避免保留已移除的区域包。较旧的浏览器可用原来的合并下载路径，也可加 `?full=1` 手动使用完整包。
4. 使用 `wrangler d1 migrations apply LEAGUE_DB --remote --config server/wrangler.toml` 更新联盟、挑战、礼物和云存档表。新环境需要先创建独立 D1 并替换配置中的数据库 ID。
5. 首次部署时用 `wrangler secret put SESSION_SECRET --config server/wrangler.toml` 配置随机会话密钥，此后按需轮换。运行 `wrangler deploy --config server/wrangler.toml`。发布后验证两个真实 TagAI 账户能建房、加入、交换或对战，并测试不同网络。
5. 生产配对由同源 Worker 的房间 API 和 Durable Objects 保存。默认 STUN 适用于能点对点直连的网络。需要跨严格 NAT 或防火墙时，在 Worker 配置 Cloudflare Realtime 的 `TURN_KEY_ID` 和 `TURN_KEY_TOKEN` 两项 Secret，游戏端会向 Worker 请求临时 TURN 凭据。

运行 `node --test server/worker.test.mjs` 检查登录交接、资源响应及房间协议。本地静态试玩仍使用 `浏览器试玩.command`。

在 iPhone 或 iPad 上，用 Safari 打开游戏首页，通过「分享 → 添加到主屏幕」安装。如果系统显示「作为网页 App 打开」，请保持开启。游戏需要联网。游戏存档仍按浏览器或主屏幕应用的本地存储保存。主屏幕应用会打开独立的 TagAI 登录窗口，完成登录后回到原来的应用继续。

在线安卓版使用 Trusted Web Activity 打开同一个网站。APK 包名为 `com.aipro.firered`，和原生离线试玩版分别安装。构建需要 JDK 17、Android SDK Platform 35、Build Tools 35.0.1，以及发布签名。运行 `mobile/android/build.sh /path/to/Pokemon-FireRed-AIPRO-Online.apk`，通过环境变量提供 `JAVA_HOME`、`ANDROID_HOME`、`APK_KEYSTORE` 和 `APK_STORE_PASS`。发布时将签名后的 APK 放到 `server/static/download/`。升级 APK 时继续使用相同签名证书。签名证书的 SHA-256 指纹必须与 `server/pwa.mjs` 中的 Digital Asset Links 一致。

### Studio 按需加载构建

Studio v0.2.26 在发布、试玩和商店核对时读取 `tagclawgame.json` 中的 `nativeRelease.directory`。该目录和本机 `dist/` 都使用按需加载的分包。`web/` 单独存放可离线启动的完整 Web 导出。

先使用 `server/export-web.py` 导出经过纹理压缩和地图数据整理的 Web 版本。用以下命令准备新的本机 Studio 目录。

```sh
node server/prepare-native.mjs /path/to/web-export /path/to/empty-studio-folder
```

输出目录必须为空。更新时使用新的输出目录，验证后再调整 `nativeRelease.directory`，避免旧分包混入新版本。确认没有进行中的上传后，使用同一候选包同步 dist 与 dist-preview，并用 npm run build 检查。旧版 Studio 只读取 dist。脚本不会修改输入的完整导出。

启动只下载引擎和开场包，进入标题后在后台下载基础场景。地图数据、城市共用模型、人物、宝可梦和音乐由游戏已有的 `WebRegion` 接口按需获取。区域包声明共享模型依赖，先挂载依赖再实例化场景；同一模型包在一次游玩中只加载一次。分包按内容哈希命名，下载后校验 SHA-256；网络中断可续传和重试。构建包含独立的 `streaming-report.json`，记录启动下载量、基础场景下载量和各分包大小。

浏览器验收需要覆盖标题先于基础场景进入、新游戏、旧存档进入不同地区、共享模型挂载、宝可梦与音乐补载，以及下载失败后的重试。测试分包资源完整性可运行 `python3 server/native-split.test.py`，下载器回归可运行 `node --test server/game-loader.test.mjs server/mobile-pack.test.mjs server/native-studio.test.mjs`。

### v0.2.0 在线数据

AIPRO Worker 使用 TagAI 游戏会话识别玩家。三槽云存档、联盟队伍、每周大师杯、日榜与周榜、每日挑战回放和礼物码存入 AIPRO 的 D1。原有登录、房间与梦幻活动继续使用各自的 Durable Object。离线玩家仍可本机存档和挑战单人联盟。

大师杯在 UTC 周一换周。每周首次打开时，服务端固定对手名单，优先使用前几周玩家的冠军队伍，空位由本工程内的联盟训练家补齐。每日挑战在 UTC 零点换日。客户端负责战斗模拟，服务端验证会话、票据归属、规则和队伍数据，并计算排名。

礼物码由运营端在 D1 的 `gifts(code,kind)` 中发行。使用游戏输入键盘支持的四个字符，类型可选 `starter` 或 `any`。兑换时原子占用全局唯一码。云存档手动上传使用版本校验，冲突时重新打开该槽查看云端记录。

礼物兑换会生成绑定账号、槽位和训练家的领取凭据。中断后可从神秘礼物菜单继续待处理的领取。同一存档重复确认会识别原凭据；历史兑换保留原记录。

登录后在暂停菜单点「保存进度」即可返回游戏。默认先保存本机并后台同步当前槽，收到「已同步到账号」后可以换设备。在新设备点「继续游戏」，单份云进度会回到原槽；有多份时优先上次游玩的槽，没有明确选择则展示列表。

断网时进度留在本机，游戏打开后自动重试。两端分别游玩或旧档缺少共同记录时，会展示两份进度供选择。可以把云档复制到空槽，覆盖前也会保留本机副本。「其他存档 → 管理存档」提供手动备份、恢复上一版及自动同步开关。

登录后可在存档菜单选择 OFFICIAL TRIAL 进入华蓝练习赛。固定租借妙蛙种子对阵杰尼龟，服务端保存每回合状态，暂停后可接续。胜利给同一账号记一枚练习印章，无交易价值。

### 真人联机对战

登录后可免费匹配。两位玩家各自操控一只皮卡丘，服务器计算移动、攻击命中和胜负。断线后可在对局有效期内重连。
