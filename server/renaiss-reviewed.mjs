// Local visual catalogue. A reviewed model never substitutes for scene grants.
import reviews from '../verification/renaiss/batch-01.json' with {type:'json'};
const approved = new Map(reviews.filter(r => r.reviewer && r.score>=95 && r.score<=100).map(r=>[r.id,r]));
export function reviewedPartner(id, attrs, meta) {
    const row=approved.get(id);
    if (!row || row.set!==attrs.Set || row.year!==attrs.Year ||
        row.number!==attrs['Card Number'] || row.name!==meta.name ||
        meta.product_type!=='GRADED_CARD' || attrs.Status!=='IN_VAULT') return null;
    return {species:row.species,edition:'prism',label:row.species+' · '+row.number};
}

import kanto from './renaiss-kanto.json' with {type:'json'};
const canonical = s=>s.normalize('NFKD').toLowerCase().replace(/[^a-z0-9]/g,'');
const speciesByName=new Map(kanto.map(s=>[canonical(s),s]));
// This is a separate preview field deliberately ignored by claims. Never use
// a provisional companion to identify the character printed on a collectible.
export async function candidatePreview(meta,card){
    if (card.edition || meta.product_type!=='GRADED_CARD' ||
        card.id==='47448126942962947145968385773494852613454301779441032542506814147931424899856') return card;
    const attrs=Object.fromEntries(meta.attributes.map(a=>[a.trait_type,a.value]));
    const category=meta.token_info?.proof_of_integrity?.fingerprint?.split('|')[0];
    if (attrs.Status!=='IN_VAULT' || !category || canonical(category)!=='pokemon' ||
        !attrs.Set || !attrs['Card Number']) return card;
    const marker=attrs.Set+' '+attrs['Card Number']+' ';
    const at=card.name.indexOf(marker);
    const title=at<0?'':card.name.slice(at+marker.length);
    const raw=title.replace(/^Mega +/i,'').replace(/^.+?['’]s +/,'')
        .replace(/[ -]+(vmax|vstar|v|ex|gx|lv[.]x)$/i,'').replace(/♀$/,' F').replace(/♂$/,' M');
    let species=speciesByName.get(canonical(raw));
    const suggested=!species;
    if (!species) {
        const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(card.id));
        species=kanto[Number(new DataView(bytes).getBigUint64(0)%BigInt(kanto.length))];
    }
    return {...card,previewSpecies:species,suggested,previewOnly:true};
}

import catalog from './renaiss-catalog.json' with {type:'json'};
// Descriptive only. Keep this outside edition, claim and battle authorization.
export function catalogMatch(meta) {
    const attrs=Object.fromEntries((meta.attributes??[]).map(a=>[a.trait_type,a.value]));
    const category=meta.token_info?.proof_of_integrity?.fingerprint?.split('|')[0];
    if(meta.product_type!=='GRADED_CARD'||!category||canonical(category)!=='pokemon') return {};
    const marker=attrs.Set+' '+attrs['Card Number']+' ';
    const at=String(meta.name).indexOf(marker);
    if(at<0) return {};
    const title=meta.name.slice(at+marker.length);
    const parts=[attrs.Set,attrs['Card Number'],title];
    if(parts.some(s=>typeof s!=='string'||s.includes('|'))) return {};
    const match=catalog[parts.join('|')];
    if(!match) return {};
    const [language,cardId,dex,species]=match;
    return {catalog:{language,cardId,dex,species}};
}
