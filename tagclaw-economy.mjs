// Server-side only. Use the authenticated player's linked wallet and a trusted
// BSC RPC. Never accept a wallet or a provider supplied by the game client.
export function tokenId(value) {
  if (
    typeof value !== "string" ||
    !/^(0|[1-9]\d{0,77})$/.test(value) ||
    BigInt(value) >= 2n ** 256n
  )
    throw Error("需要十进制 uint256 格式的 Token ID");
  return value;
}

export async function resolveAsset(rule, wallet, id, rpc) {
  const address = /^0x[0-9a-f]{40}$/i;
  if (!address.test(wallet) || /^0x0{40}$/i.test(wallet))
    throw Error("请核对已登录玩家的钱包");
  const owner = wallet.toLowerCase();
  if (rule.matchId !== null && tokenId(id) !== rule.matchId) return null;
  const word = BigInt(tokenId(id)).toString(16).padStart(64, "0");
  if ((await rpc("eth_chainId", [])) !== "0x38") throw Error("需要 BSC 网络");
  const block = await rpc("eth_getBlockByNumber", ["finalized", false]);
  if (!/^0x[0-9a-f]{64}$/i.test(block?.hash)) throw Error("无法确认最终区块");
  const multi = rule.standard === "ERC-1155";
  const data = multi
    ? "0x00fdd58e" + owner.slice(2).padStart(64, "0") + word
    : "0x6352211e" + word;
  const result = await rpc("eth_call", [
    { to: rule.contract, data },
    { blockHash: block.hash, requireCanonical: true },
  ]);
  if (!/^0x[0-9a-f]{64}$/i.test(result)) throw Error("无法核验 NFT 持仓");
  const quantity = multi
    ? BigInt(result)
    : BigInt(result) === BigInt(owner)
      ? 1n
      : 0n;
  if (!quantity) return null;
  return {
    key: rule.key,
    assetId: "56:" + rule.contract + ":" + id,
    quantity: String(quantity),
    model: rule.model,
    blockHash: block.hash,
  };
}

const rules = [
  {
    "rows": [
      {
        "by": "attribute",
        "attribute": "edition",
        "value": "ash",
        "asset": "小智的皮卡丘",
        "model": "ash",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "attribute",
        "attribute": "edition",
        "value": "tea",
        "asset": "茶会皮卡丘",
        "model": "tea",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "attribute",
        "attribute": "edition",
        "value": "burning_shadows",
        "asset": "燃烧暗影皮卡丘",
        "model": "burning_shadows",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "attribute",
        "attribute": "edition",
        "value": "fossil",
        "asset": "化石系列急冻鸟",
        "model": "fossil",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "102215953072623909458359492794784963514519739591749453450294260054679850673425",
        "asset": "Gengar #673425",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "58878058431577993535771826183801206150264003639905570335036239618533348054716",
        "asset": "Venusaur #054716",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "98618683450392182991214953725626921936650729124366417891983463207208691652976",
        "asset": "Eevee #652976",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "27817212555527770361503298019194266838206791715300651318517741940296094525410",
        "asset": "Snorlax #525410",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "114156124222614092978983070740544869903815978934816489467826512760076820548575",
        "asset": "Charizard #548575",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "75126025577217143199406270018083958946769222631612093557014301660618691985470",
        "asset": "Psyduck #985470",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "62326182141364919470359190167406334405874582809537517917207065797478085815478",
        "asset": "Mewtwo #815478",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      },
      {
        "by": "id",
        "attribute": "",
        "value": "83068325889215238524477670766760961004433947140915879698370316175162321251580",
        "asset": "Blastoise #251580",
        "model": "prism",
        "scene": "partners",
        "grants": [
          "role",
          "battle"
        ],
        "policy": "next",
        "history": true
      }
    ],
    "key": "renaiss_partner",
    "contract": "0xf8646a3ca093e97bb404c3b25e675c0394dd5b30",
    "matchId": null,
    "standard": "ERC-721",
    "model": "茶会皮卡丘使用 project/assets/aipro_3d/lets_go_collector_pikachu.glb（27,048 三角面，保留蒙皮权重与 UV），游戏内装配绿漆茶帽、花饰、官方标记与 token 尾号。收藏版急冻鸟为 24,992 三角面，装配冰晶冠。 prism 使用关都物种模型与按完整 Token ID 生成的晶环。",
    "rights": "持有者可选择存档领取 5 级伙伴并培养、出战；外观随卡版，重复领取可恢复本机交付。队伍满员可送入盒子或替换已收回的队员。转让后再次核验确认失效时转为培养纪念；链路暂不可用时保留培养记录。",
    "display": "游戏开始页面与暂停菜单的 Renaiss 收藏伙伴入口共用卡片列表，可查看卡片并领取；出战入口核验资格，游戏内铭牌展示 token 尾号。",
    "mapping": "日版 SM-P（2017，75）→ 皮卡丘（红帽与金边帽檐）；日版 SM-P（2019，325）→ 茶会皮卡丘（绿漆茶帽与花饰）；英文 Burning Shadows（2017，40）→ 皮卡丘（紫金头饰与焰色宝石）；英文 Fossil（1999，2）→ 急冻鸟（冰晶冠）。同卡版可匹配不同序号，按 BSC 合约与完整 token ID 区分领取记录。 按 Renaiss 官方元数据读取系列、卡号、年份及入库状态。茶会皮卡丘样本评级证书为 PSA130223771。 另有八枚按完整 Token ID 单独匹配的在库 Pokémon 评级卡，逐枚校验系列、年份、卡号与名称。"
  }
];
export function entitlement(key, wallet, id, rpc) {
  const rule = rules.find(item => item.key === key);
  if (!rule) throw Error("未配置此权益");
  return resolveAsset(rule, wallet, id, rpc);
}
// Shared by the editor, simulator and generated server SDK. The game supplies
// verified attributes and server-owned history, never client assertions.
export const templates = {
  game: "游戏准入",
  area: "场景准入",
  role: "角色解锁",
  skin: "皮肤解锁",
  battle: "参与战斗",
  boost: "属性加成",
  discount: "商城折扣",
  reward: "特殊奖励",
  custom: "自定义",
};
export const timing = {
  next: "下次使用时",
  immediate: "收到转出事件时",
  round: "本局结束后",
  permanent: "首次获得后永久保留",
};

/** @param {string|null} matchId */
export function parseRows(input, matchId = null) {
  const rows = typeof input === "string" ? JSON.parse(input) : input;
  if (!Array.isArray(rows) || rows.length > 100)
    throw Error("每个集合最多配置 100 条映射");
  const seen = new Set();
  return rows.map((r, i) => {
    const fail = (msg) => {
      throw Error("映射 " + (i + 1) + " · " + msg);
    };
    if (!r || !["id", "attribute", "all"].includes(r.by))
      fail("请选择匹配方式");
    const clean = (s, required = true) => {
      if (typeof s !== "string" || s.length > 256 || (required && !s.trim()))
        fail("请填写匹配条件、资产、模型和场景");
      return s.trim();
    };
    const attribute = r.by === "attribute" ? clean(r.attribute) : "";
    const value = r.by === "all" ? "" : clean(r.value);
    if (
      r.by === "id" &&
      (!/^(0|[1-9]\d{0,77})$/.test(value) ||
        BigInt(value) >= 2n ** 256n ||
        (matchId !== null && value !== matchId))
    )
      fail("Token ID 无效或超出当前范围");
    const scene = clean(r.scene);
    if (
      !Array.isArray(r.grants) ||
      !r.grants.length ||
      !r.grants.every(
        (g) => typeof g === "string" && Object.hasOwn(templates, g),
      )
    )
      fail("请选择至少一项权益");
    const grants = [...new Set(r.grants)];
    for (const g of grants) {
      const k = JSON.stringify([scene, g, r.by, attribute, value]);
      if (seen.has(k)) fail("同一场景的匹配条件与权益不能重复");
      seen.add(k);
    }
    if (
      !Object.hasOwn(timing, r.policy) ||
      typeof r.policy !== "string" ||
      typeof r.history !== "boolean"
    )
      fail("请选择转出规则");
    return {
      by: r.by,
      attribute,
      value,
      asset: clean(r.asset),
      model: clean(r.model, false),
      scene,
      grants,
      policy: r.policy,
      history: r.history,
    };
  });
}

export function matchScene(rows, id, attributes, scene, grant) {
  const matches = rows.filter(
    (r) =>
      r.scene === scene &&
      r.grants.includes(grant) &&
      (r.by === "all" ||
        (r.by === "id"
          ? id === r.value
          : Object.hasOwn(attributes, r.attribute) &&
            attributes[r.attribute] === r.value)),
  );
  if (matches.length > 1) throw Error("同一场景命中多条映射，请消除冲突");
  return matches[0] ?? null;
}

// A receipt belongs to one authenticated player, wallet, NFT, grant and rule.
// Persist it server-side. Never accept a receipt or event from a client.
export function transition(row, scope, previous, held, event = "use") {
  const binding = JSON.stringify([scope, row]);
  const before = previous?.binding === binding && previous.active === true;
  const active =
    held ||
    (before &&
      (row.policy === "permanent" ||
        (row.policy === "round" &&
          ["transfer", "tick"].includes(event) &&
          previous.inRound) ||
        (row.policy === "next" && event === "transfer")));
  return {
    binding,
    active: !!active,
    inRound:
      !!active &&
      (event === "begin" ||
        (["transfer", "tick"].includes(event) && !!previous?.inRound)),
    archived: !!row.history && before && !active,
  };
}

// Embedded after the generated rules. Only call from the game server.
export async function sceneAccess(
  key,
  wallet,
  id,
  rpc,
  { scene, grant, attributes = {}, previous, event = "use" },
) {
  const rule = rules.find((item) => item.key === key);
  if (
    !rule ||
    !rule.rows ||
    (rule.matchId !== null && rule.matchId !== tokenId(id))
  )
    return null;
  const row = matchScene(rule.rows, tokenId(id), attributes, scene, grant);
  if (!row) return null;
  const owned = await resolveAsset(rule, wallet, id, rpc);
  const scope = [key, wallet.toLowerCase(), rule.contract, id, scene, grant];
  const receipt = transition(row, scope, previous, !!owned, event);
  return {
    allowed: receipt.active,
    asset: receipt.active ? row.asset : null,
    model: receipt.active ? row.model : null,
    ownership: owned,
    receipt,
  };
}

// Use only with a fresh entitlement() result inside the same trusted request.
// This avoids a second RPC when the game resolves the edition after ownerOf.
export function sceneAccessFor(owned, scene, grant, attributes = {}) {
  if (!owned) return null;
  const rule = rules.find((item) => item.key === owned.key);
  if (!rule?.rows || !owned.assetId.startsWith("56:" + rule.contract + ":"))
    return null;
  const id = tokenId(owned.assetId.split(":")[2]);
  if (rule.matchId !== null && rule.matchId !== id) return null;
  const row = matchScene(rule.rows, id, attributes, scene, grant);
  return row
    ? {
        asset: row.asset,
        model: row.model,
        policy: row.policy,
        history: row.history,
      }
    : null;
}
