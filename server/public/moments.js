// Local Web and Studio use the same optional player interface. Do not buffer
// captures across scenes or let a missing/older SDK interrupt the game.
(() => {
    let playing = false, current, announced;
    function sync() {
        const sdk = window.TagClawPlayer?.moments;
        if (typeof sdk?.setGameplay !== 'function') return null;
        if (sdk !== current || announced !== playing) {
            const state = playing;
            const result = sdk.setGameplay(state);
            if (typeof result?.catch === 'function') result.catch(() => {
                if (current === sdk && announced === state) current = null;
            });
            current = sdk;
            announced = playing;
        }
        return sdk;
    }
    window.aiproMoments = {
        setGameplay(active) {
            playing = active === true;
            try { sync(); } catch { current = null; }
        },
        capture(event, title, priority) {
            if (!playing) return false;
            try {
                const sdk = sync();
                if (typeof sdk?.capture !== 'function') return false;
                const result = sdk.capture({event, title, priority:Number(priority)});
                if (typeof result?.catch === 'function') result.catch(() => {});
                return result !== false;
            } catch { return false; }
        }
    };
    window.aiproMoments.setGameplay(false);
})();
