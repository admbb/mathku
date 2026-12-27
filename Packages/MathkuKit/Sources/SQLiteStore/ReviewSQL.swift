enum ReviewSQL {
    // Dedicated review journal, separate from the future full library schema.
    static let cards = """
        CREATE TABLE review_card(
          id TEXT PRIMARY KEY, profile TEXT NOT NULL, lineage TEXT NOT NULL, problem TEXT NOT NULL,
          kind TEXT NOT NULL CHECK(kind IN ('whole','part','solution')), target TEXT NOT NULL,
          revision INTEGER NOT NULL CHECK(revision>0), epoch INTEGER NOT NULL DEFAULT 1 CHECK(epoch>0),
          version INTEGER NOT NULL DEFAULT 0 CHECK(version>=0),
          UNIQUE(profile,lineage,problem,kind,target), UNIQUE(profile,id,revision,epoch)
        ) STRICT
        """
    static let events = """
        CREATE TABLE journal(
          seq INTEGER PRIMARY KEY, op TEXT UNIQUE NOT NULL, profile TEXT NOT NULL, card TEXT NOT NULL,
          epoch INTEGER NOT NULL, revision INTEGER NOT NULL, attempt TEXT UNIQUE,
          expected INTEGER NOT NULL CHECK(expected>=0), rating INTEGER, ms INTEGER NOT NULL CHECK(ms>0),
          reverses TEXT UNIQUE REFERENCES journal(op),
          CHECK((attempt IS NOT NULL AND rating IS NOT NULL AND rating BETWEEN 1 AND 3 AND reverses IS NULL)
             OR (attempt IS NULL AND rating IS NULL AND reverses IS NOT NULL)),
          UNIQUE(card,expected),
          FOREIGN KEY(profile,card,revision,epoch) REFERENCES review_card(profile,id,revision,epoch)
        ) STRICT
        """
    static let create = """
        INSERT INTO review_card(id,profile,lineage,problem,kind,target,revision) VALUES(?,?,?,?,?,?,?)
        ON CONFLICT(profile,lineage,problem,kind,target) DO NOTHING
        """
    static let find = """
        SELECT id,revision,epoch,version FROM review_card
        WHERE profile=? AND lineage=? AND problem=? AND kind=? AND target=?
        """
    static let lookup = """
        SELECT profile,card,epoch,revision,attempt,expected,rating,ms FROM journal
        WHERE op=? AND reverses IS NULL
        """
    static let advance = """
        UPDATE review_card SET version=version+1
        WHERE profile=? AND id=? AND epoch=? AND revision=? AND version=?
        """
    static let rate = """
        INSERT INTO journal(op,profile,card,epoch,revision,attempt,expected,rating,ms)
        VALUES(?,?,?,?,?,?,?,?,?)
        """
    static let latest = """
        SELECT op FROM journal WHERE profile=? ORDER BY seq DESC LIMIT 1
        """
    static let undo = """
        INSERT INTO journal(op,profile,card,epoch,revision,expected,ms,reverses) VALUES(?,?,?,?,?,?,?,?)
        """
    static let count = """
        SELECT count(*) FROM journal j WHERE profile=? AND rating IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM journal u WHERE u.reverses=j.op)
        """
}
