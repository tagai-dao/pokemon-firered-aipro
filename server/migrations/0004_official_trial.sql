CREATE TABLE official_runs (
 id TEXT PRIMARY KEY, player TEXT NOT NULL, event TEXT NOT NULL, rules INTEGER NOT NULL,
 seed INTEGER NOT NULL, turn INTEGER NOT NULL DEFAULT 0, hp INTEGER NOT NULL DEFAULT 32,
 foe INTEGER NOT NULL DEFAULT 32, energy INTEGER NOT NULL DEFAULT 0,
 outcome TEXT NOT NULL DEFAULT 'active', score INTEGER NOT NULL DEFAULT 0,
 last_move TEXT NOT NULL DEFAULT '', opened INTEGER NOT NULL
);
CREATE UNIQUE INDEX official_active ON official_runs(player,event) WHERE outcome='active';
CREATE INDEX official_owner ON official_runs(player,event,opened);
CREATE TABLE trial_rewards (
 player TEXT NOT NULL, event TEXT NOT NULL, reward TEXT NOT NULL, run TEXT NOT NULL REFERENCES official_runs(id),
 PRIMARY KEY(player,event,reward)
);
CREATE TRIGGER record_trial_win AFTER UPDATE OF outcome ON official_runs
WHEN OLD.outcome='active' AND NEW.outcome='win' BEGIN
 INSERT OR IGNORE INTO trial_rewards VALUES(NEW.player,NEW.event,'practice_stamp',NEW.id);
END;
