# AIPRO 游戏结账接口

练习赛购买按钮打开 /checkout 弹窗，签名页按当前钱包的链上余额显示实际购买价格。玩家进入游戏时完成 TagAI 登录。已验证的钱包会话直接进入签名页；会话过期、缺少钱包或玩家选择重新连接时才发起 checkout 授权。TagAI 回调的一次性凭据必须由发起登录的浏览器兑换；服务端从已验证的身份读取钱包地址，签发本次订单的签名页 URL。若原会话已登录，验证的玩家 ID 必须与原会话匹配。TAGAI_NFT_CHECKOUT=enabled 控制结账流程。

在 tagai-ui 提交 158487f 的检出目录执行 git apply /path/to/nft-checkout.patch，将新页面随 TagAI 正常构建和发布。接口为 GET /bsc/pokemon/nft-checkout?wallet=0x…&order=UUID。该 URL 只打开页面。签名页要求当前 TagAI 账号、钱包和 BSC 链匹配，显示铸造价及需要的兑换支出。玩家点击一次确认启动订单，钱包按需请求签名。查询参数只接受预期钱包，无法指定合约、收款人或 calldata。游戏根据练习赛服务端的链上持仓复核放行。

签名页复用 tagai-ui 的 V15 quoteCurve、executeCurve 与 getPreparedWalletClient。NFT 和代币地址固定；已有 NFT 时提示返回游戏；AIPRO 足额时直接进入授权或铸造；余额不足时发起固定输入兑换，最低输出覆盖缺口，输出保护为 50 个基点；额度不足时为 NFT 合约授权本次所需额度；最后由同一钱包 mint(0)。各笔交易独立上链，中断后已兑换代币及已批准额度留在钱包。若曲线进入上市流程，兑换报价自动停止，需接入上市后的路由。tiptag-api 现有 POST /action/commerce 可构造代币购买交易；此实现直接复用同域 UI 的报价与签名功能。合约仓库与 API 服务无需发布变更。

上线验收包括匹配与不匹配的钱包、余额足够时跳过兑换、已有额度时跳过授权、拒签后刷新余额、白名单费用减免、报价过期和游戏内重新验证。正式支付入口应在签名页发布并完成钱包验收后开启。

### 常青市 Pokemon NFT Gacha

游戏 Worker 的 `/gacha` 根据游戏会话打开 TagAI 签名页。在已包含抽卡页的 tagai-ui 检出中应用同目录的 `pokemon-gacha.patch`（原页面 Git blob 为 `582ca056`），发布 TagAI 页面后再发布游戏。该页面通过现有钱包会话和 BSC 客户端报价、签名与核对所有权。游戏和签名页分别更新，部署任一端都无法单独启用完整流程。

柜台展示来自 BegBet BSC 的 NFTListed 记录：listing 3（梦幻 V）、15（雷丘）、16（皮卡丘）。卡图为 BegBet Renaiss 元数据中 image 的缩略图，展品不代表实时库存。链上交易固定使用 BegBet Core 的共享池，包含 bStocks 代币包。抽取与领取为两笔交易，刷新后以该钱包存储的交易哈希恢复。协议退款由 BegBet Portfolio 处理。

游戏内柜台使用 `/gacha?embed=1`。签名页与游戏窗口互相校验来源，再显示签名控件；按 S 确认当前操作，钱包仍要求玩家授权。返回游戏会收起签名页，保留已提交的订单。重新打开后可以继续查看或保留。背包和暂停菜单通过 `/api/wallet/assets` 读取已登录钱包在同一个已确认区块的余额、收藏卡总数及分页卡片明细。
