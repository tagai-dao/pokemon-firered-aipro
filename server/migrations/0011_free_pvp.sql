-- Keep completed matches and historical accounting. Active games can finish normally.
DROP TRIGGER pvp_pair;
DROP TRIGGER pvp_single_reward;
DELETE FROM pvp_seats WHERE match_id IS NULL;
CREATE TRIGGER pvp_reward_queue_closed BEFORE INSERT ON pvp_seats BEGIN
 SELECT RAISE(ABORT,'division_closed');
END;

DROP TRIGGER pvp_end;
CREATE TRIGGER pvp_end AFTER UPDATE OF phase ON pvp_matches
WHEN OLD.phase='active' AND NEW.phase<>'active' BEGIN
 DELETE FROM pvp_seats WHERE match_id=NEW.id;
 DELETE FROM pvp_free_seats WHERE match_id=NEW.id;
END;

-- Stop older Worker versions from creating new entitlements or allocations during rollout.
CREATE TRIGGER pvp_entries_closed BEFORE INSERT ON pvp_entries BEGIN
 SELECT RAISE(ABORT,'division_closed');
END;
CREATE TRIGGER pvp_settlement_closed BEFORE INSERT ON pvp_settlements BEGIN
 SELECT RAISE(ABORT,'division_closed');
END;
CREATE TRIGGER pvp_allocation_closed BEFORE INSERT ON pvp_allocations BEGIN
 SELECT RAISE(ABORT,'division_closed');
END;
