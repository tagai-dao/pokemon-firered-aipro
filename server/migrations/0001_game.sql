CREATE TABLE champion_teams (
  player TEXT NOT NULL, submission TEXT NOT NULL, week TEXT NOT NULL,
  mode TEXT NOT NULL, name TEXT NOT NULL, team TEXT NOT NULL, bst REAL NOT NULL,
  score REAL NOT NULL, points TEXT NOT NULL, time_ms INTEGER NOT NULL, ranked INTEGER NOT NULL,
  created INTEGER NOT NULL, PRIMARY KEY(player, submission)
);
CREATE INDEX champion_board ON champion_teams(week,mode,ranked,score DESC,time_ms);
CREATE INDEX champion_pool ON champion_teams(player,created DESC);
CREATE TABLE cups (week TEXT PRIMARY KEY, entrants TEXT NOT NULL);
CREATE TABLE attempts (
  token TEXT PRIMARY KEY, player TEXT NOT NULL, kind TEXT NOT NULL, challenge TEXT NOT NULL,
  tier TEXT NOT NULL, speed TEXT NOT NULL, team TEXT NOT NULL, opened INTEGER NOT NULL,
  day TEXT NOT NULL, result TEXT, time_ms INTEGER, name TEXT, attempt_id TEXT, replay TEXT
);
CREATE INDEX attempt_board ON attempts(kind,challenge,tier,speed,day,result,player);
CREATE INDEX attempt_owner ON attempts(player,opened);
CREATE UNIQUE INDEX attempt_finish ON attempts(player,attempt_id) WHERE attempt_id IS NOT NULL;
CREATE TABLE gifts (code TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('starter','any')),
  player TEXT, species TEXT, redeemed INTEGER);
CREATE TABLE saves (player TEXT NOT NULL, slot INTEGER NOT NULL CHECK(slot BETWEEN 0 AND 2),
  revision INTEGER NOT NULL, snapshot TEXT NOT NULL, PRIMARY KEY(player,slot));
CREATE TABLE gift_checks (player TEXT PRIMARY KEY, hour INTEGER NOT NULL, count INTEGER NOT NULL);
