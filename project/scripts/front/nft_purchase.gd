extends RefCounted

const CHECKOUT := "https://pokemon.tagai.fun/checkout"


static func open() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			const url = 'https://pokemon.tagai.fun/checkout';
			const popup = window.open('about:blank', '_blank', 'popup,width=480,height=680');
			if (popup) {
				popup.opener = null;
				popup.location.replace(url);
			} else {
				window.location.assign(url);
			}
		""")
	else:
		OS.shell_open(CHECKOUT)
