# AIPRO 游戏结账接口

游戏端复用 GET /api/nft-mint-quote。响应的 checkout 字段默认为 null。TagAI 签名页上线后，在游戏 Worker 设置 TAGAI_NFT_CHECKOUT=enabled。登录会话包含有效钱包时，响应附带固定 TagAI 域名的结账 URL，地址取自已验证会话。该响应禁止缓存。游戏已有的美元价格为公开铸造成本估值，实际 BNB 支出以签名页的兑换报价为准。

在 tagai-ui 提交 c5ae606 的检出目录执行 git apply /path/to/nft-checkout.patch，将新页面随 TagAI 正常构建和发布。接口为 GET /bsc/pokemon/nft-checkout?wallet=0x…&order=UUID。该 URL 只打开页面。签名页要求当前 TagAI 账号、钱包和 BSC 链匹配，展示每步金额后由玩家点击确认。查询参数只接受预期钱包，无法指定合约、收款人或 calldata。游戏根据练习赛服务端的链上持仓复核放行。

签名页复用 tagai-ui 的 V15 quoteCurve、executeCurve 与 getPreparedWalletClient。NFT 和代币地址固定；已有 NFT 时提示返回游戏；AIPRO 足额时直接进入授权或铸造；余额不足时发起固定输入兑换，最低输出覆盖缺口，输出保护为 50 个基点；额度不足时为 NFT 合约授权本次所需额度；最后由同一钱包 mint(0)。各笔交易独立上链，中断后已兑换代币及已批准额度留在钱包。若曲线进入上市流程，兑换报价自动停止，需接入上市后的路由。tiptag-api 现有 POST /action/commerce 可构造代币购买交易；此实现直接复用同域 UI 的报价与签名功能。合约仓库与 API 服务无需发布变更。

上线验收包括匹配与不匹配的钱包、余额足够时跳过兑换、已有额度时跳过授权、拒签后刷新余额、白名单费用减免、报价过期和游戏内重新验证。正式支付入口应在签名页发布并完成钱包验收后开启。
