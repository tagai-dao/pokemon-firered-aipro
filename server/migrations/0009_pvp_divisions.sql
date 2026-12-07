-- Preserve existing paid seats and their weekly NFT uniqueness constraints.
ALTER TABLE pvp_matches ADD COLUMN rewarded INTEGER NOT NULL DEFAULT 1 CHECK(rewarded IN (0,1));
CREATE TABLE pvp_free_seats (
 player TEXT PRIMARY KEY, week INTEGER NOT NULL, joined INTEGER NOT NULL, match_id TEXT REFERENCES pvp_matches(id)
);
CREATE INDEX pvp_free_wait ON pvp_free_seats(week,joined) WHERE match_id IS NULL;
CREATE TRIGGER pvp_single_free BEFORE INSERT ON pvp_free_seats BEGIN
 SELECT CASE WHEN EXISTS(SELECT 1 FROM pvp_seats WHERE player=NEW.player)
 THEN RAISE(ABORT,'already_seated') END;
END;
CREATE TRIGGER pvp_single_reward BEFORE INSERT ON pvp_seats BEGIN
 SELECT CASE WHEN EXISTS(SELECT 1 FROM pvp_free_seats WHERE player=NEW.player)
 THEN RAISE(ABORT,'already_seated') END;
 SELECT CASE WHEN (SELECT count(*) FROM pvp_matches WHERE rewarded=1
 AND started>=NEW.joined-86400000 AND NEW.player IN (a,b))>=5
 THEN RAISE(ABORT,'reward_limit') END;
END;
CREATE INDEX pvp_a_starts ON pvp_matches(a,started);
CREATE INDEX pvp_b_starts ON pvp_matches(b,started);
CREATE TRIGGER pvp_free_pair AFTER INSERT ON pvp_free_seats BEGIN
 INSERT INTO pvp_matches(id,week,a,b,started,updated,rewarded)
 SELECT lower(hex(randomblob(16))),NEW.week,player,NEW.player,NEW.joined,NEW.joined,0
 FROM pvp_free_seats WHERE week=NEW.week AND match_id IS NULL AND player<>NEW.player AND joined>=NEW.joined-15000
 ORDER BY joined,player LIMIT 1;
 UPDATE pvp_free_seats SET match_id=(SELECT id FROM pvp_matches WHERE phase='active' AND b=NEW.player AND rewarded=0)
 WHERE match_id IS NULL AND player IN (
 SELECT a FROM pvp_matches WHERE phase='active' AND b=NEW.player AND rewarded=0 UNION
 SELECT b FROM pvp_matches WHERE phase='active' AND b=NEW.player AND rewarded=0);
END;
DROP TRIGGER pvp_end;
CREATE TRIGGER pvp_end AFTER UPDATE OF phase ON pvp_matches
WHEN OLD.phase='active' AND NEW.phase<>'active' BEGIN
 INSERT INTO pvp_finishes(match_id,week,finished_ms,winner,loser)
 SELECT NEW.id,NEW.week,NEW.updated,NEW.winner,CASE NEW.winner WHEN NEW.a THEN NEW.b ELSE NEW.a END
 WHERE NEW.rewarded=1 AND NEW.phase='ko' AND NEW.winner IN (NEW.a,NEW.b)
 AND NEW.week=(NEW.updated/1000+259200)/604800;
 DELETE FROM pvp_seats WHERE match_id=NEW.id;
 DELETE FROM pvp_free_seats WHERE match_id=NEW.id;
END;
