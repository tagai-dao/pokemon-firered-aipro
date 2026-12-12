extends RefCounted

const CHECKOUT := "https://pokemon.tagai.fun/checkout"


static func open() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("""
			(() => {
				if (window.aiproNative && window.TagClawPlayer?.backend?.openIdentityShop) {
					window.TagClawPlayer.backend.openIdentityShop().catch(console.error);
					return true;
				}
				const url = 'https://pokemon.tagai.fun/checkout';
				const popup = window.open('about:blank', '_blank', 'popup,width=480,height=680');
				if (popup) {
					popup.opener = null;
					popup.location.replace(url);
					window.addEventListener("focus", () => document.querySelector("canvas")?.focus(), {once:true});
					return true;
				}
				return false;
			})()
		"""))
	else:
		return OS.shell_open(CHECKOUT) == OK
