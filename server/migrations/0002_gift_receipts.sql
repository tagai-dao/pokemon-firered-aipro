ALTER TABLE gifts ADD COLUMN receipt TEXT;
ALTER TABLE gifts ADD COLUMN slot INTEGER;
ALTER TABLE gifts ADD COLUMN trainer TEXT;
ALTER TABLE gifts ADD COLUMN delivered INTEGER;
CREATE UNIQUE INDEX gift_receipt ON gifts(receipt) WHERE receipt IS NOT NULL;
CREATE INDEX pending_gifts ON gifts(player,delivered);
