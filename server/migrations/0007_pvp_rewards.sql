CREATE TABLE pvp_entries (
 week INTEGER NOT NULL, player TEXT NOT NULL, wallet TEXT NOT NULL,
 token_id TEXT NOT NULL, block_hash TEXT NOT NULL,
 PRIMARY KEY(week,player), UNIQUE(week,wallet), UNIQUE(week,token_id)
);

CREATE TABLE pvp_finishes (
 match_id TEXT PRIMARY KEY, week INTEGER NOT NULL, finished_ms INTEGER NOT NULL,
 winner TEXT NOT NULL, loser TEXT NOT NULL, CHECK(winner<>loser),
 CHECK(week=(finished_ms/1000+259200)/604800),
 FOREIGN KEY(week,winner) REFERENCES pvp_entries(week,player),
 FOREIGN KEY(week,loser) REFERENCES pvp_entries(week,player)
);

CREATE VIEW pvp_weekly_weights AS
WITH participants AS (
 SELECT match_id,week,finished_ms,winner AS player,loser AS opponent,2 AS points FROM pvp_finishes
 UNION ALL
 SELECT match_id,week,finished_ms,loser,winner,1 FROM pvp_finishes
), meetings AS (
 SELECT *, row_number() OVER (PARTITION BY week,player,opponent ORDER BY finished_ms,match_id) AS meeting FROM participants
), eligible AS (
 SELECT *, row_number() OVER (PARTITION BY week,player ORDER BY finished_ms,match_id) AS fixture FROM meetings WHERE meeting=1
)
SELECT week,player,sum(points) AS weight,count(*) AS matches FROM eligible WHERE fixture<=5 GROUP BY week,player;
