CREATE TABLE pvp_matches (
 id TEXT PRIMARY KEY, week INTEGER NOT NULL, a TEXT NOT NULL, b TEXT NOT NULL,
 started INTEGER NOT NULL, updated INTEGER NOT NULL, revision INTEGER NOT NULL DEFAULT 0,
 state TEXT, phase TEXT NOT NULL DEFAULT 'active' CHECK(phase IN ('active','ko','draw','expired')),
 winner TEXT, CHECK(a<>b)
);

CREATE TABLE pvp_seats (
 player TEXT PRIMARY KEY, week INTEGER NOT NULL, joined INTEGER NOT NULL, match_id TEXT REFERENCES pvp_matches(id),
 FOREIGN KEY(week,player) REFERENCES pvp_entries(week,player)
);

CREATE INDEX pvp_active_time ON pvp_matches(updated) WHERE phase='active';

CREATE INDEX pvp_waiting ON pvp_seats(week,joined) WHERE match_id IS NULL;

CREATE TRIGGER pvp_pair AFTER INSERT ON pvp_seats BEGIN
 INSERT INTO pvp_matches(id,week,a,b,started,updated)
 SELECT lower(hex(randomblob(16))),NEW.week,player,NEW.player,NEW.joined,NEW.joined FROM pvp_seats
 WHERE week=NEW.week AND match_id IS NULL AND player<>NEW.player AND joined>=NEW.joined-15000
 ORDER BY joined,player LIMIT 1;
 UPDATE pvp_seats SET match_id=(SELECT id FROM pvp_matches WHERE phase='active' AND b=NEW.player)
 WHERE match_id IS NULL AND player IN (
 SELECT a FROM pvp_matches WHERE phase='active' AND b=NEW.player UNION
 SELECT b FROM pvp_matches WHERE phase='active' AND b=NEW.player);
END;

CREATE TRIGGER pvp_end AFTER UPDATE OF phase ON pvp_matches
WHEN OLD.phase='active' AND NEW.phase<>'active' BEGIN
 INSERT INTO pvp_finishes(match_id,week,finished_ms,winner,loser)
 SELECT NEW.id,NEW.week,NEW.updated,NEW.winner,CASE NEW.winner WHEN NEW.a THEN NEW.b ELSE NEW.a END
 WHERE NEW.phase='ko' AND NEW.winner IN (NEW.a,NEW.b) AND NEW.week=(NEW.updated/1000+259200)/604800;
 DELETE FROM pvp_seats WHERE match_id=NEW.id;
END;
