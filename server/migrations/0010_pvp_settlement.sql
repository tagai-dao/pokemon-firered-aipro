-- A pool operator registers one verified, earmarked funding event per closed week.
-- Token base units are decimal strings to avoid SQLite's 64-bit integer limit.
CREATE TABLE pvp_budgets (
 week INTEGER PRIMARY KEY, units TEXT NOT NULL, token TEXT NOT NULL,
 source_ref TEXT NOT NULL UNIQUE, pool TEXT NOT NULL
);
CREATE TABLE pvp_settlements (
 week INTEGER PRIMARY KEY REFERENCES pvp_budgets(week), token TEXT NOT NULL,
 source_ref TEXT UNIQUE NOT NULL, total_weight INTEGER NOT NULL, remainder TEXT NOT NULL
);
CREATE TABLE pvp_allocations (
 week INTEGER NOT NULL REFERENCES pvp_settlements(week), player TEXT NOT NULL,
 wallet TEXT NOT NULL, units TEXT NOT NULL, weight INTEGER NOT NULL,
 PRIMARY KEY(week,player), UNIQUE(week,wallet)
);
