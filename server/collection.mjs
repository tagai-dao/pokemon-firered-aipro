import {reviewedPartner,candidatePreview,catalogMatch} from './renaiss-reviewed.mjs';
import { entitlement, sceneAccessFor } from '../tagclaw-economy.mjs';
import { finalizedRead } from './bsc-read.mjs';

const contract = '0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const metadataRoot = 'https://www.renaiss.xyz/index/token/bsc/0xF8646A3Ca093e97Bb404c3b25e675C0394DD5b30/';
const promo = 'Pokémon Japanese SM-P-Sun and Moon Promotional Cards';
const editions = [
    [promo,'75','2017','Pikachu','ash','小智的皮卡丘'],
    [promo,'325','2019','Pikachu','tea','茶会皮卡丘'],
    ['Pokémon Burning Shadows','40','2017','Pikachu','burning_shadows','燃烧暗影皮卡丘'],
    ['Pokémon Fossil','2','1999','Articuno','fossil','化石系列急冻鸟'],
];

export function identifyCard(meta, id) {
    if (meta.token_info?.token_id !== id || meta.token_info?.contract_address?.toLowerCase() !== contract ||
        meta.token_info?.chain !== 'BSC Mainnet') throw Error('metadata_identity');
    const attrs = Object.fromEntries((meta.attributes ?? []).map(x => [x.trait_type,x.value]));
    const edition = editions.find(([set,number,year]) =>
        set === attrs.Set && number === attrs['Card Number'] && year === attrs.Year);
    const card = {id, name:String(meta.name), serial:String(attrs.Serial ?? '')};
    if (!edition) return {...card,...reviewedPartner(id,attrs,meta)};
    if (meta.product_type !== 'GRADED_CARD' || attrs.Status !== 'IN_VAULT') return card;
    return {...card, species:edition[3], edition:edition[4], label:edition[5]};
}

async function metadata(id) {
    const response = await fetch(metadataRoot+'0x'+BigInt(id).toString(16).padStart(64,'0')+'/metadata.json',
        {signal:AbortSignal.timeout(8000)});
    if (!response.ok) throw Error('metadata_unavailable');
    const meta=await response.json();
    return {...await candidatePreview(meta,identifyCard(meta,id)),...catalogMatch(meta)};
}

export async function collection(request, env, session, body, json, read=finalizedRead, cardInfo=metadata) {
    const wallet=typeof session?.wallet === 'string' ? session.wallet.toLowerCase() : '';
    if (!session?.player || !/^0x[0-9a-f]{40}$/.test(wallet)) return json({},401);
    if (request.method !== 'POST' || request.headers.get('Origin') !== env.GAME_ORIGIN) return json({},403);
    const input=await body(request,2048).catch(()=>null);
    if (!input || !['list','claim','verify'].includes(input.op)) return json({},400);
    const word=n=>BigInt(n).toString(16).padStart(64,'0');
    try {
        if (input.op==='list') {
            const page=input.page ?? 0;
            if (!Number.isSafeInteger(page) || page<0 || page>1000000) return json({},400);
            const result=await read(env,async (_,call)=>{
                const address=wallet.slice(2).padStart(64,'0');
                const total=BigInt(await call(contract,'0x70a08231'+address));
                const start=BigInt(page)*3n;
                const ids=[];
                for (let i=start;i<total && i<start+3n;i++)
                    ids.push(BigInt(await call(contract,'0x2f745c59'+address+word(i))).toString());
                return {ids,more:start+3n<total};
            });
            const cards=await Promise.all(result.ids.map(async id=>{
                try {
                    const card=await cardInfo(id);
                    if (card.edition!=='prism') return card;
                    // Recheck the linked wallet at a finalized block after loading metadata.
                    const owned=await read(env,async (block,_call,_balance,_gas,rpc)=>{
                        const asset=await entitlement('renaiss_partner',wallet,id,rpc);
                        return asset?.assetId==='56:'+contract+':'+id && asset.blockHash===block.hash ? asset : null;
                    });
                    const previewOnly=!owned || ['role','battle'].some(grant=>
                        sceneAccessFor(owned,'partners',grant,{edition:card.edition})?.model!==card.edition);
                    return {...card,previewOnly};
                }
                catch { return {id,name:'卡片资料暂时不可用'}; }
            }));
            return json({cards,more:result.more},200);
        }
        const {id,trainer,slot}=input;
        if (typeof id!=='string' || !/^[1-9][0-9]{0,77}$/.test(id) || BigInt(id)>=2n**256n ||
            !Number.isInteger(slot) || slot<0 || slot>2 || typeof trainer!=='string' ||
            !trainer.length || trainer.length>128) return json({},400);
        // The collection grant checks ownership only. Card edition, vault status,
        // and the authenticated game account remain independent requirements.
        const snap=await read(env,async (block,_call,_balance,_gas,rpc)=>{
            const asset=await entitlement('renaiss_partner',wallet,id,rpc);
            if (asset && (asset.assetId!=='56:'+contract+':'+id || asset.blockHash!==block.hash))
                throw Error('collection_binding_mismatch');
            return {block:Number(BigInt(block.number)),asset};
        });
        if (!snap.asset) return json({error:'not_owner'},403);
        const db=env.LEAGUE_DB;
        if (input.op==='claim') {
            const card=await cardInfo(id);
            const mapping=sceneAccessFor(snap.asset,'partners','role',{edition:card.edition});
            if (!card.edition || mapping?.model!==card.edition) return json({error:'unsupported'},422);
            await db.prepare(`INSERT INTO collection_partners(token,player,wallet,trainer,slot,edition,species,revision,block)
                VALUES(?,?,?,?,?,?,?,1,?)
                ON CONFLICT(token) DO UPDATE SET
                player=excluded.player,wallet=excluded.wallet,trainer=excluded.trainer,slot=excluded.slot,
                revision=collection_partners.revision+1,block=excluded.block
                WHERE collection_partners.wallet<>excluded.wallet AND collection_partners.block<excluded.block`)
                .bind(id,session.player,wallet,trainer,slot,card.edition,card.species,snap.block).run();
        }
        // Advance the observed block even on a retry so an older transfer check
        // cannot replace a claim after a newer ownership observation.
        await db.prepare('UPDATE collection_partners SET block=? WHERE token=? AND player=? AND wallet=? AND block<?')
            .bind(snap.block,id,session.player,wallet,snap.block).run();
        const row=await db.prepare('SELECT player,wallet,edition,species,revision,block FROM collection_partners WHERE token=?').bind(id).first();
        if (row && row.block>snap.block) return json({error:'collection_unavailable'},503);
        if (!row || row.player!==session.player || row.wallet!==wallet) return json({error:'claim_required'},409);
        // One reusable partner per token. Trainer and slot record first use for
        // this owner only. Never rebind or mint a second grant on a save switch.
        const access=sceneAccessFor(snap.asset,'partners',input.op==='claim'?'role':'battle',{edition:row.edition});
        if (!access || access.model!==row.edition) return json({error:'unsupported'},422);
        return json({id,edition:access.model,species:row.species,revision:row.revision},200);
    } catch { return json({error:'collection_unavailable'},503); }
}
