-- UTC Monday expressed as an integer week index. Shadow records never authorize transfers.
CREATE TABLE trial_shadow_runs (
 run TEXT PRIMARY KEY REFERENCES official_runs(id), week INTEGER NOT NULL,
 wallet TEXT NOT NULL, token_id TEXT NOT NULL, block_hash TEXT NOT NULL
);
CREATE TABLE trial_shadow_entries (
 week INTEGER NOT NULL, player TEXT NOT NULL, wallet TEXT NOT NULL, token_id TEXT NOT NULL,
 PRIMARY KEY(week,player), UNIQUE(week,wallet), UNIQUE(week,token_id)
);
CREATE TRIGGER bind_trial_shadow BEFORE INSERT ON trial_shadow_runs BEGIN
 INSERT OR IGNORE INTO trial_shadow_entries SELECT NEW.week,player,NEW.wallet,NEW.token_id
 FROM official_runs WHERE id=NEW.run AND outcome='active' AND turn=0;
 SELECT CASE WHEN NOT EXISTS (
 SELECT 1 FROM trial_shadow_entries e JOIN official_runs r ON r.player=e.player
 WHERE r.id=NEW.run AND r.turn=0 AND r.outcome='active' AND e.week=NEW.week
 AND e.wallet=NEW.wallet AND e.token_id=NEW.token_id
 ) THEN RAISE(ABORT,'shadow_binding_conflict') END;
END;
CREATE TABLE trial_shadow_weights (
 week INTEGER NOT NULL, player TEXT NOT NULL, category TEXT NOT NULL,
 run TEXT NOT NULL, PRIMARY KEY(week,player,category)
);
CREATE TRIGGER score_trial_shadow AFTER UPDATE OF outcome ON official_runs
WHEN OLD.outcome='active' AND NEW.outcome IN ('win','loss') BEGIN
 INSERT OR IGNORE INTO trial_shadow_weights
 SELECT week, NEW.player, 'finish', NEW.id FROM trial_shadow_runs
 WHERE run=NEW.id AND week=(unixepoch()+259200)/604800;
 INSERT OR IGNORE INTO trial_shadow_weights
 SELECT week, NEW.player, 'win', NEW.id FROM trial_shadow_runs
 WHERE run=NEW.id AND NEW.outcome='win' AND week=(unixepoch()+259200)/604800;
END;
