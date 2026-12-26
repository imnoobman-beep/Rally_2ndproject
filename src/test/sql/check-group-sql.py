"""Static consistency checks for the manually maintained MySQL scripts.

Run from any working directory. Does not connect to or modify a database.
This complements, but does not replace, testing against isolated MySQL.
"""
from pathlib import Path
import re

resources = Path(__file__).resolve().parents[2] / "main" / "resources"
schema = (resources / "group-schema.sql").read_text(encoding="utf-8")
reset = (Path(__file__).resolve().parent / "fixtures/group-reset-test-fixture.sql").read_text(encoding="utf-8")
assert {p.name for p in resources.glob("group-*.sql")} == {"group-schema.sql", "group-demo-seed.sql"}
assert not list((resources / "migrations").glob("*.sql"))
assert not (resources / "maintenance/group-demo-cleanup.sql").exists()

tables = dict(re.findall(
    r"CREATE TABLE IF NOT EXISTS (group_\w+)\s*\((.*?)\) ENGINE=InnoDB",
    schema, re.S,
))
assert len(tables) == 38 and 'group_demo_initialization' in tables
assert len(re.findall(r"CREATE OR REPLACE VIEW group_\w+", schema)) == 2
deleted = re.findall(r"DELETE FROM (group_\w+);", reset)
assert len(deleted) == 37 and set(deleted) == set(tables) - {'group_demo_initialization'}
for table, definition in tables.items():
    for parent in re.findall(r"REFERENCES (group_\w+)\(", definition):
        assert parent in tables
        assert deleted.index(table) < deleted.index(parent), (table, parent)
for table in ("group_club", "group_club_event", "group_recruitment"):
    assert "venue_info JSON NULL" in tables[table]
for table in ("lease", "observation", "activity"):
    assert "club_id BIGINT NULL" in tables["group_proximity_" + table]
assert "ends_at_utc DATETIME(3) NULL" in tables["group_club_event"]
assert "closed_at DATETIME(3) NULL" in tables["group_club"]
assert "created_at DATETIME(3) NULL" in tables["group_club_notice"]
assert "image_data MEDIUMBLOB NULL" in tables["group_club_post"]
assert not re.search(r"\b(?:DROP DATABASE|DROP TABLE|TRUNCATE TABLE|DELETE FROM)\b", schema, re.I)
# All historical upgrades are managed in the single schema file.
for procedure in (
    "rally_upgrade_group_proximity_pairs", "rally_upgrade_group_venue_info",
    "rally_upgrade_group_workspace", "rally_upgrade_group_club_management",
    "rally_upgrade_group_application_message", "rally_upgrade_group_roles_and_levels",
    "rally_upgrade_match_score", "rally_upgrade_group_proximity_account",
):
    assert f"CALL {procedure}();" in schema, procedure
demo = (resources / "group-demo-seed.sql").read_text(encoding="utf-8")
assert not re.search(r"\b(?:DELETE|TRUNCATE|ALTER|DROP TABLE|DROP DATABASE)\b", demo, re.I)
assert set(re.findall(r"INSERT INTO (group_\w+)", demo)) <= set(tables)
assert 'INSERT IGNORE INTO group_demo_initialization' in demo
assert 'IF ROW_COUNT() = 0 THEN' in demo
print("PASS: 37 group tables + seed marker, 2 views, test reset dependency order, single schema, one-time demo seed")

common = (resources / "rally.sql").read_text(encoding="utf-8")
assert not re.search(r"\b(?:DROP DATABASE|DROP TABLE|TRUNCATE TABLE|DELETE FROM)\b", common, re.I)
assert common.count("FROM information_schema.columns") == 5
match_upgrade = (resources / "match-score-journal.sql").read_text(encoding="utf-8")
assert not re.search(r"\b(?:DROP DATABASE|DROP TABLE|TRUNCATE TABLE|DELETE FROM)\b", match_upgrade, re.I)
assert match_upgrade.split("USE rally;", 1)[1].strip() in common
assert match_upgrade.split("USE rally;", 1)[1].strip() in schema  # migration 008 reads these columns
assert "WHERE @rally_member_new" in common
print("PASS common SQL non-destructive policy")
