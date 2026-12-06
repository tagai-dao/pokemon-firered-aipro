// Read-only preview. Input is the public wallet-level export of one closed shadow week.
// node server/trial-shadow-settlement.mjs <week-index> <budget-in-base-units> < weights.json
import {readFileSync} from 'node:fs';
import {trialWeek,rewardToken} from './trial-shadow.mjs';

const week=Number(process.argv[2]);
const budget=BigInt(process.argv[3]);
if (!Number.isSafeInteger(week) || week<0 || week>=trialWeek() || budget<0n) throw Error('Invalid closed week or budget');
const weights=JSON.parse(readFileSync(0,'utf8'));
const finished=new Set();
const won=new Set();
for (const row of weights) {
    if (row.week!==week || !/^0x[a-f0-9]{40}$/.test(row.wallet)) throw Error('Invalid weekly entry');
    const group={finish:finished,win:won}[row.category];
    if (!(group instanceof Set) || group.has(row.wallet)) throw Error('Invalid or duplicate weight');
    group.add(row.wallet);
}
for (const wallet of won) if (!finished.has(wallet)) throw Error('Missing finish');
const share=(percent,count)=>count ? budget*percent/100n/BigInt(count) : 0n;
const finish=share(25n,finished.size), win=share(75n,won.size);
const allocations=[...finished].sort().map(wallet=>({wallet,amount:String(finish+(won.has(wallet)?win:0n))}));
const carry=budget-finish*BigInt(finished.size)-win*BigInt(won.size);
console.log(JSON.stringify({phase:'shadow',week,rewardToken,budget:String(budget),carry:String(carry),allocations},null,2));
