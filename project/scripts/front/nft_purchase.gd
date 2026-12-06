extends RefCounted

const MARKET := "https://tagai.fun/bsc/tag-detail/AIPRO?tab=play&play=nft"


static func open(dialog: PkDialogBox) -> void:
	var zh := TranslationServer.get_locale().begins_with("zh")
	var response: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/nft-mint-quote", {})
	var checkout := "https://pokemon.tagai.fun/checkout"
	var quote := "报价暂不可用" if zh else "Quote unavailable"
	if response.code == 200 and response.body.has("native") and response.body.has("token"):
		var terms: Dictionary = response.body
		quote = "%s AIPRO + %s BNB" % [terms.token, terms.native]
		if terms.get("usd") != null:
			quote += " (≈ $%s USD)" % terms.usd
	var note := "使用参赛的 TagAI 账号验证钱包后继续购买。Gas 另计。" if zh else "Verify your game wallet with TagAI to continue. Gas is extra."
	var action: String = await dialog.ask_choice("AIPRO NFT", quote + "\n" + note, [
		{"id":"buy","label":"支付 BNB/ AIPRO 购买" if zh else "Buy with BNB / AIPRO"},
		{"id":"market","label":"出售 NFT？前往交易页" if zh else "Sell an NFT on the marketplace"},
		{"id":"back","label":"BACK"}])
	if action == "buy":
		OS.shell_open(checkout)
	elif action == "market":
		OS.shell_open(MARKET)
