CREATE TABLE previous_saves (
  player TEXT NOT NULL, slot INTEGER NOT NULL, revision INTEGER NOT NULL, snapshot TEXT NOT NULL,
  PRIMARY KEY(player,slot)
);
CREATE TRIGGER preserve_previous_save BEFORE UPDATE ON saves BEGIN
  INSERT INTO previous_saves VALUES(OLD.player,OLD.slot,OLD.revision,OLD.snapshot)
  ON CONFLICT(player,slot) DO UPDATE SET revision=excluded.revision,snapshot=excluded.snapshot;
END;
