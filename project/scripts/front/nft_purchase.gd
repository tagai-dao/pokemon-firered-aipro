extends RefCounted

const CHECKOUT := "https://nutbox.app/bsc/community/0x67DdB10B8F15a1D87a2237d9b51b97fc00e1FC7F"


static func open() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("""
			(() => {
				if (typeof window.aiproOpenIdentityShop === 'function') {
					return Boolean(window.aiproOpenIdentityShop());
				}
				const url = 'https://nutbox.app/bsc/community/0x67DdB10B8F15a1D87a2237d9b51b97fc00e1FC7F';
				const popup = window.open('about:blank', '_blank');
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
