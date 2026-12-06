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
	var note := "公开铸造价，Gas 另计。暂不支持仅用 BNB 支付。" if zh else "Public mint price, plus gas. BNB-only checkout unavailable."
	if not checkout.is_empty():
		note = "可用 BNB 兑换并铸造，Gas 另计。" if zh else "Swap BNB and mint. Gas is extra."
	var action: String = await dialog.ask_choice("AIPRO NFT", quote + "\n" + note, [
		{"id":"buy","label":"在 TagAI 购买" if zh else "Buy on TagAI"},
		{"id":"market","label":"出售 NFT？前往交易页" if zh else "Sell an NFT on the marketplace"},
		{"id":"back","label":"BACK"}])
	if action == "buy" and not checkout.is_empty():
		OS.shell_open(checkout)
	elif action in ["buy", "market"]:
		OS.shell_open(MARKET)
