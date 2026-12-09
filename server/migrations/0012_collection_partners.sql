CREATE TABLE collection_partners(
    token TEXT PRIMARY KEY, player TEXT NOT NULL, wallet TEXT NOT NULL,
    trainer TEXT NOT NULL, slot INTEGER NOT NULL CHECK(slot BETWEEN 0 AND 2),
    edition TEXT NOT NULL, species TEXT NOT NULL, revision INTEGER NOT NULL, block INTEGER NOT NULL
);
