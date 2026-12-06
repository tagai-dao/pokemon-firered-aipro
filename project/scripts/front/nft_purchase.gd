extends RefCounted

const MARKET := "https://tagai.fun/bsc/tag-detail/AIPRO?tab=play&play=nft"


static func open(dialog: PkDialogBox) -> void:
	var zh := TranslationServer.get_locale().begins_with("zh")
	var response: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/nft-mint-quote", {})
	var checkout := ""
	var quote := "报价暂不可用" if zh else "Quote unavailable"
	if response.code == 200 and response.body.has("native") and response.body.has("token"):
		var terms: Dictionary = response.body
		if terms.get("checkout") is String and str(terms.checkout).begins_with("https://tagai.fun/bsc/pokemon/nft-checkout?wallet="):
			checkout = terms.checkout
		quote = "%s AIPRO + %s BNB" % [terms.token, terms.native]
		if terms.get("usd") != null:
			quote += " (≈ $%s USD)" % terms.usd
	var note := "暂无法获取钱包购买入口。请确认已登录 TagAI 并绑定钱包。" if zh else "Wallet checkout unavailable. Check your TagAI login and linked wallet."
	if not checkout.is_empty():
		note = "已有 NFT 可直接参赛。购买时优先使用 AIPRO，余额不足时用 BNB 补足。Gas 另计。" if zh else "Already own an NFT? Return to play. Otherwise use AIPRO and swap BNB for any shortfall. Gas is extra."
	var action: String = await dialog.ask_choice("AIPRO NFT", quote + "\n" + note, [
		{"id":"buy","label":"支付 BNB/ AIPRO 购买" if zh else "Buy with BNB / AIPRO","disabled":checkout.is_empty()},
		{"id":"market","label":"出售 NFT？前往交易页" if zh else "Sell an NFT on the marketplace"},
		{"id":"back","label":"BACK"}])
	if action == "buy" and not checkout.is_empty():
		OS.shell_open(checkout)
	elif action == "market":
		OS.shell_open(MARKET)
