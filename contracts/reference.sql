-- SQLite 参考约束，空库验证用。每次连接都须启用外键。
PRAGMA foreign_keys = ON;
BEGIN;
CREATE TABLE problem_revision (
  lineage TEXT NOT NULL, problem TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision>=1),
  content_json TEXT NOT NULL CHECK(json_valid(content_json)),
  PRIMARY KEY(lineage,problem,revision)
) STRICT;
CREATE TABLE target (
  lineage TEXT NOT NULL, problem TEXT NOT NULL, revision INTEGER NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('whole','part','solution')), target_id TEXT NOT NULL,
  CHECK((kind='whole' AND target_id='') OR (kind!='whole' AND length(target_id)>0)),
  PRIMARY KEY(lineage,problem,revision,kind,target_id),
  FOREIGN KEY(lineage,problem,revision) REFERENCES problem_revision
) STRICT;
CREATE TABLE card (
  id TEXT PRIMARY KEY, profile TEXT NOT NULL,
  lineage TEXT NOT NULL, problem TEXT NOT NULL, revision INTEGER NOT NULL,
  kind TEXT NOT NULL, target_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('active','paused','retired')),
  epoch INTEGER NOT NULL DEFAULT 1 CHECK(epoch>0),
  version INTEGER NOT NULL DEFAULT 0 CHECK(version>=0),
  FOREIGN KEY(id,epoch) REFERENCES cycle(card_id,epoch) DEFERRABLE INITIALLY DEFERRED,
  UNIQUE(profile,lineage,problem,kind,target_id),
  UNIQUE(id,lineage,problem,kind,target_id),
  FOREIGN KEY(lineage,problem,revision,kind,target_id) REFERENCES target
) STRICT;
CREATE TABLE cycle (
  card_id TEXT NOT NULL REFERENCES card(id), epoch INTEGER NOT NULL CHECK(epoch>0),
  state_json TEXT NOT NULL CHECK(json_valid(state_json)), due_ms INTEGER NOT NULL,
  PRIMARY KEY(card_id,epoch)
) STRICT;
CREATE TABLE review_event (
  event_id TEXT PRIMARY KEY, op_id TEXT NOT NULL UNIQUE, card_id TEXT NOT NULL, epoch INTEGER NOT NULL,
  lineage TEXT NOT NULL, problem TEXT NOT NULL, revision INTEGER NOT NULL, kind TEXT NOT NULL, target_id TEXT NOT NULL,
  action TEXT NOT NULL CHECK(action IN ('rate','undo')), rating INTEGER CHECK(rating BETWEEN 1 AND 3),
  reverses TEXT UNIQUE, occurred_ms INTEGER NOT NULL, day_key TEXT NOT NULL,
  before_json TEXT NOT NULL CHECK(json_valid(before_json)), after_json TEXT NOT NULL CHECK(json_valid(after_json)),
  config_id TEXT NOT NULL, counters_json TEXT NOT NULL CHECK(json_valid(counters_json)),
  CHECK((action='rate' AND rating IS NOT NULL AND reverses IS NULL) OR
        (action='undo' AND rating IS NULL AND reverses IS NOT NULL AND reverses<>event_id)),
  FOREIGN KEY(card_id,epoch) REFERENCES cycle,
  FOREIGN KEY(card_id,lineage,problem,kind,target_id) REFERENCES card(id,lineage,problem,kind,target_id),
  FOREIGN KEY(lineage,problem,revision,kind,target_id) REFERENCES target,
  FOREIGN KEY(reverses) REFERENCES review_event(event_id)
) STRICT;
CREATE TRIGGER validate_event BEFORE INSERT ON review_event BEGIN
  SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM card WHERE id=NEW.card_id AND status='active'
      AND epoch=NEW.epoch AND revision=NEW.revision) THEN RAISE(ABORT,'inactive or stale card') END;
  SELECT CASE WHEN NEW.action='undo' AND NOT EXISTS(
      SELECT 1 FROM review_event WHERE event_id=NEW.reverses AND card_id=NEW.card_id
      AND epoch=NEW.epoch AND revision=NEW.revision AND action='rate') THEN RAISE(ABORT,'wrong undo') END;
END;
CREATE TRIGGER immutable_event_update BEFORE UPDATE ON review_event BEGIN SELECT RAISE(ABORT,'append only'); END;
CREATE TRIGGER immutable_event_delete BEFORE DELETE ON review_event BEGIN SELECT RAISE(ABORT,'append only'); END;
CREATE TRIGGER immutable_revision BEFORE UPDATE ON problem_revision BEGIN SELECT RAISE(ABORT,'new revision required'); END;
CREATE TABLE upgrade_choice (
  card_id TEXT NOT NULL, lineage TEXT NOT NULL, problem TEXT NOT NULL, kind TEXT NOT NULL, target_id TEXT NOT NULL,
  from_rev INTEGER NOT NULL, to_rev INTEGER NOT NULL CHECK(to_rev>from_rev),
  decision TEXT NOT NULL CHECK(decision IN ('pending','inherit','restart','retire','superseded')),
  PRIMARY KEY(card_id,to_rev),
  FOREIGN KEY(card_id,lineage,problem,kind,target_id) REFERENCES card(id,lineage,problem,kind,target_id),
  FOREIGN KEY(lineage,problem,from_rev,kind,target_id) REFERENCES target,
  FOREIGN KEY(lineage,problem,to_rev) REFERENCES problem_revision
) STRICT;
CREATE TABLE annotation (
  id TEXT PRIMARY KEY, card_id TEXT NOT NULL, epoch INTEGER NOT NULL,
  lineage TEXT NOT NULL, problem TEXT NOT NULL, revision INTEGER NOT NULL, kind TEXT NOT NULL, target_id TEXT NOT NULL,
  note TEXT NOT NULL, ink_digest TEXT,
  FOREIGN KEY(card_id,epoch) REFERENCES cycle,
  FOREIGN KEY(card_id,lineage,problem,kind,target_id) REFERENCES card(id,lineage,problem,kind,target_id),
  FOREIGN KEY(lineage,problem,revision,kind,target_id) REFERENCES target
) STRICT;
CREATE INDEX queue_due ON cycle(due_ms,card_id);
CREATE INDEX by_profile ON card(profile,status,id);
CREATE INDEX by_day ON review_event(day_key,card_id,occurred_ms);
CREATE VIEW active_queue AS SELECT c.id,c.profile,c.problem,c.kind,c.target_id,c.revision,c.epoch,s.due_ms
  FROM card c JOIN cycle s ON s.card_id=c.id AND s.epoch=c.epoch WHERE c.status='active';
PRAGMA user_version=1;
COMMIT;


