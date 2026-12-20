// Named entrypoint, available only through the Play Worker's private service binding.
import { WorkerEntrypoint } from 'cloudflare:workers';
import { exchangePlayIdentity } from './worker.mjs';
export { default, GameState, MewCard } from './worker.mjs';

export class PlayIdentity extends WorkerEntrypoint {
    exchange(request) {
        return exchangePlayIdentity(this.env, request);
    }
}
