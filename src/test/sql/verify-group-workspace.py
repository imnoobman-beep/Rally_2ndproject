r"""Run the phase-3 DB/service smoke checks on a NEW local MySQL 8.4 instance.

Usage: mvn -o test-compile, then
    python src/test/sql/verify-group-workspace.py "C:\Program Files\MySQL\MySQL Server 8.4"

No connection to the workstation's default/server database is made.
"""
from pathlib import Path
import subprocess
import tempfile
import socket
import time
import os
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
base = Path(sys.argv[1]).resolve()
temp_root = Path(tempfile.gettempdir()).resolve()
# On the managed Windows workstation the explicit user Temp path is writable.
windows_temp = Path.home() / "AppData/Local/Temp"
if windows_temp.is_dir():
    temp_root = windows_temp.resolve()
root = Path(tempfile.mkdtemp(prefix="rally-phase3-mysql-", dir=temp_root)).resolve()
data = root / "data"
data.mkdir()
ext = ".exe" if os.name == "nt" else ""
mysql, mysqld = (base / "bin" / (name + ext) for name in ("mysql", "mysqld"))
run = None
verified = False
try:
    r = subprocess.run([str(mysqld), "--no-defaults", "--initialize-insecure",
        f"--basedir={base}", f"--datadir={data}", f"--log-error={root/'init.log'}"],
        capture_output=True, timeout=65)
    if r.returncode:
        raise RuntimeError((root / "init.log").read_text(errors="replace")[-2000:])
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    args = [str(mysql), "--no-defaults", "--protocol=TCP", "-h127.0.0.1", f"-P{port}",
        "-uroot", "--skip-password", "--batch", "--raw", "--skip-column-names",
        "--default-character-set=utf8mb4"]
    run = subprocess.Popen([str(mysqld), "--no-defaults", f"--basedir={base}",
        f"--datadir={data}", f"--port={port}", "--bind-address=127.0.0.1",
        "--mysqlx=OFF", f"--log-error={root/'server.log'}", "--innodb-buffer-pool-size=64M"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def sql(script):
        q = subprocess.run(args, input=script.encode("utf-8"), stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, timeout=45)
        if q.returncode:
            raise RuntimeError(q.stderr.decode("utf-8", "replace")[-1800:])
        return q.stdout.decode("utf-8", "replace").strip()

    for i in range(40):
        if run.poll() is not None:
            raise RuntimeError((root / "server.log").read_text(errors="replace")[-1500:])
        try:
            actual = sql("SELECT @@datadir;")
            if Path(actual).resolve() != data.resolve():
                raise RuntimeError("Not isolated")
            verified = True
            break
        except RuntimeError:
            time.sleep(.5)
    if not verified:
        raise RuntimeError("Could not verify isolated datadir")
    print("PASS isolated MySQL", flush=True)

    resources = ROOT / "src/main/resources"
    schema = (resources / "group-schema.sql").read_text(encoding="utf-8")
    common = (resources / "rally.sql").read_text(encoding="utf-8")
    sql(common)
    sql("USE rally; UPDATE member SET nickname='preserve' WHERE id='test';"
        "INSERT INTO match_entry(title,match_date,match_type,location_name) VALUES('preserve','2030-01-01','SINGLE','court');"
        "ALTER TABLE match_entry DROP COLUMN end_time;")
    sql(common)
    assert sql("USE rally; SELECT nickname FROM member WHERE id='test'; SELECT title FROM match_entry;").splitlines() == ["preserve", "preserve"]
    assert sql("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='rally' AND table_name='match_entry' AND column_name='end_time';") == "1"
    sql(schema)
    sql(schema)
    sql(common)
    assert sql("USE rally; SELECT nickname FROM member WHERE id='test'; SELECT title FROM match_entry;").splitlines() == ["preserve", "preserve"]
    print("PASS common SQL fresh, missing column repair, repeat and data preservation", flush=True)
    # Simulate a previous installation only in the verified test directory.
    sql("USE rally; ALTER TABLE group_club_event DROP COLUMN ends_at_utc;"
        "ALTER TABLE group_club_event DROP COLUMN venue_info;"
        "ALTER TABLE group_club DROP COLUMN venue_info;"
        "ALTER TABLE group_recruitment DROP COLUMN venue_info;"
        "ALTER TABLE group_proximity_activity ADD UNIQUE KEY uq_proximity_activity_a (observation_a),"
        " ADD UNIQUE KEY uq_proximity_activity_b (observation_b);"
        "ALTER TABLE group_proximity_activity DROP INDEX uq_proximity_activity_pair, DROP INDEX ix_proximity_activity_b;"
        "DROP TABLE group_proximity_setting;"
        "ALTER TABLE group_proximity_lease DROP INDEX ix_proximity_lease_account, MODIFY club_id BIGINT NOT NULL;"
        "ALTER TABLE group_proximity_observation MODIFY club_id BIGINT NOT NULL;"
        "ALTER TABLE group_proximity_activity MODIFY club_id BIGINT NOT NULL;"
        "ALTER TABLE group_club_post DROP COLUMN image_data;"
        "ALTER TABLE group_club DROP COLUMN closed_at;"
        "ALTER TABLE group_application DROP COLUMN message;"
        "ALTER TABLE group_club_member DROP COLUMN message;"
        "DROP TABLE group_recruitment_talk;"
        "DROP TABLE group_event_waitlist;"
        "DROP TABLE group_venue_review;"
        "DROP TABLE group_analysis_link;"
        "DROP TABLE group_match_link;"
        "ALTER TABLE group_club_member DROP COLUMN staff;"
        "ALTER TABLE member DROP COLUMN local_grade, DROP COLUMN national_grade, DROP COLUMN playing_since;"
        "ALTER TABLE group_club_notice DROP COLUMN created_at, DROP COLUMN edited_at;"
        "INSERT INTO group_club(name,region,venue,schedule_label,owner)"
        " VALUES('legacy','test','court','weekly','user:legacy');"
        "INSERT INTO group_club_event(club_id,title,starts_at_utc,venue)"
        " VALUES(1,'old event','2030-01-01','court');"
        "INSERT INTO group_club_notice(club_id,title,body) VALUES(1,'old notice','kept');"
        "INSERT INTO group_club_post(club_id,actor,category,title,body,created_at)"
        " VALUES(1,'user:legacy','GENERAL','old post','legacy text',UTC_TIMESTAMP(3));"
        "INSERT INTO group_proximity_lease(token,club_id,actor,issued_at_ms,expires_at_ms)"
        " VALUES('00000000000000a1',1,'user:legacy',1,90000),('00000000000000b1',1,'user:friend',1,90000);"
        "INSERT INTO group_proximity_observation(club_id,observer_token,peer_token,started_at_ms,ended_at_ms)"
        " VALUES(1,'00000000000000a1','00000000000000b1',1000,31000),(1,'00000000000000b1','00000000000000a1',2000,32000);")
    # Existing teams run only the consolidated file, including all legacy upgrades.
    sql(schema)
    assert sql("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='rally' "
        "AND table_name IN ('group_club','group_club_event','group_recruitment') AND column_name='venue_info';") == "3"
    assert sql("SELECT COUNT(DISTINCT index_name) FROM information_schema.statistics WHERE table_schema='rally' "
        "AND table_name='group_proximity_activity' AND index_name IN ('uq_proximity_activity_pair','ix_proximity_activity_b');") == "2"
    assert sql("SELECT COUNT(*) FROM information_schema.statistics WHERE table_schema='rally' "
        "AND table_name='group_proximity_activity' AND index_name IN ('uq_proximity_activity_a','uq_proximity_activity_b');") == "0"
    # The records made in a club keep it, and records of an account need none.
    assert sql("USE rally; SELECT club_id,started_at_ms,ended_at_ms FROM group_proximity_activity;") == "1\t2000\t31000"
    assert sql("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='rally' AND column_name='club_id'"
        " AND table_name LIKE 'group\\_proximity\\_%' AND is_nullable='YES';") == "3"
    assert sql("USE rally; SELECT COUNT(*) FROM group_proximity_setting;") == "0"  # nobody is switched on by the update
    sql("USE rally; DELETE FROM group_proximity_activity; DELETE FROM group_proximity_observation; DELETE FROM group_proximity_lease;")
    sql("USE rally; INSERT INTO group_match_link(match_id,event_id,actor,created_here,created_at)"
        " VALUES(1,1,'user:legacy',TRUE,UTC_TIMESTAMP(3));")
    sql(schema)
    assert sql("USE rally; SELECT COUNT(*) FROM group_match_link; SELECT title FROM match_entry;").splitlines() == ["1", "preserve"]
    try:
        sql("USE rally; INSERT INTO group_analysis_link(analysis_id,actor,subject,created_at)"
            " VALUES(1,'user:a','user:a',UTC_TIMESTAMP(3));")
    except RuntimeError as error:
        assert "Check constraint" in str(error), error
    else:
        raise AssertionError("an analysis link needs exactly one activity")
    sql("USE rally; DELETE FROM group_match_link;")
    assert sql("USE rally; SELECT CONCAT(nickname,':',local_grade IS NULL,':',playing_since IS NULL)"
        " FROM member WHERE id='test';") == "preserve:1:1"
    sql(schema)
    assert sql("USE rally; SELECT CONCAT(n.body,':',n.created_at IS NULL,':',c.closed_at IS NULL)"
        " FROM group_club_notice n JOIN group_club c ON c.id=n.club_id;") == "kept:1:1"
    actual = sql("USE rally; SELECT CONCAT(title,':',ends_at_utc IS NULL)"
        " FROM group_club_event WHERE id=1;"
        "SELECT CONCAT(body,':',image_data IS NULL) FROM group_club_post WHERE id=1;")
    assert actual.splitlines() == ["old event:1", "legacy text:1"], repr(actual)
    print("PASS fresh schema, repeated migration, legacy data preservation", flush=True)

    m2 = Path.home() / ".m2/repository"
    keys = ["org/springframework/spring-*/5.3.39/*.jar",
        "com/fasterxml/jackson/core/*/2.13.5/*.jar", "com/mysql/mysql-connector-j/8.4.0/*.jar",
        "com/google/protobuf/protobuf-java/*/*.jar", "javax/servlet/javax.servlet-api/4.0.1/*.jar",
        "com/nimbusds/nimbus-jose-jwt/10.11.1/*.jar"]
    jars = [str(p) for k in keys for p in m2.glob(k)
        if not any(s in p.name for s in ("-sources", "-javadoc"))]
    cp = os.pathsep.join([str(ROOT / "target/classes"), str(ROOT / "target/test-classes"), *jars])
    subprocess.run(["java", "-Djava.awt.headless=true", "-cp", cp,
        "com.rally.group.service.WorkspaceSmoke",
        f"jdbc:mysql://127.0.0.1:{port}/rally?connectionTimeZone=UTC&allowPublicKeyRetrieval=true&useSSL=false",
        str(data)], check=True, timeout=60)
    subprocess.run(["java", "-Djava.awt.headless=true", "-cp", cp,
        "com.rally.group.service.ActivityLinkCheck",
        f"jdbc:mysql://127.0.0.1:{port}/rally?serverTimezone=Asia/Seoul&characterEncoding=UTF-8&allowPublicKeyRetrieval=true&useSSL=false",
        str(data)], check=True, timeout=60)
    sql((ROOT / "src/test/sql/fixtures/group-reset-test-fixture.sql").read_text(encoding="utf-8"))
    assert int(sql("USE rally; SELECT (SELECT COUNT(*) FROM group_match_link) + (SELECT COUNT(*) FROM group_club);")) == 0
    assert int(sql("USE rally; SELECT COUNT(*) FROM match_entry;")) > 0
    print("PASS reset clears group data only", flush=True)

    # Seed once, with a single shared, current test anchor; all later edits must remain unchanged.
    from datetime import datetime, timedelta, timezone
    reference = datetime.now(timezone(timedelta(hours=9))).replace(microsecond=0).strftime("%Y-%m-%d %H:%M:%S")
    demo = f"SET @rally_demo_reference_kst = '{reference}';\n" + (resources / "group-demo-seed.sql").read_text(encoding="utf-8")
    sql("USE rally; INSERT INTO member(id,pw,name,email) VALUES('teammate','x','teammate','t@example.com'),"
        "('demo_other','x','other demo','demo_other@rally.test');"
        "INSERT INTO group_club(name,region,venue,schedule_label,owner) VALUES('[TEST] mine','r','v','s','user:teammate');"
        "INSERT INTO group_club_event(club_id,title,starts_at_utc,venue) SELECT id,'mine',UTC_TIMESTAMP(3),'v' FROM group_club;"
        "INSERT INTO group_recruitment(title,recruitment_type,starts_at_utc,location_name,capacity)"
        " VALUES('[TEST] mine','PARTNER','2030-01-01','v',1);"
        "INSERT INTO group_recruitment_owner SELECT id,'user:teammate' FROM group_recruitment;"
        "INSERT INTO match_entry(title,match_date,match_type,location_name,host_id) VALUES('[TEST] mine','2030-01-01','S','v','teammate');"
        "INSERT INTO analysis_job(member_id,title) VALUES('teammate','[TEST] mine');")

    names = sql("SELECT table_name FROM information_schema.tables WHERE table_schema='rally'"
        " AND table_type='BASE TABLE' ORDER BY table_name;").splitlines()
    def snapshot(include_marker=True):
        tables = names if include_marker else [name for name in names if name != "group_demo_initialization"]
        return sql("USE rally; CHECKSUM TABLE " + ",".join(tables) + ";")
    # Reserved account collision: no data nor initialization state can be committed.
    sql("USE rally; INSERT INTO member(id,pw,name,email) VALUES('demo_new','x','real','real@example.com');")
    before_collision = snapshot()
    try:
        sql(demo)
    except RuntimeError as error:
        assert "real account" in str(error), error
    else:
        raise AssertionError("seed must not adopt a real account")
    assert snapshot() == before_collision
    sql("USE rally; DELETE FROM member WHERE id='demo_new';")

    # Inject a failure after initialization starts; the marker must roll back with all data.
    sql("USE rally;\nDELIMITER $$\nCREATE TRIGGER rally_demo_seed_test_failure BEFORE INSERT ON group_club FOR EACH ROW "
        "BEGIN IF NEW.owner LIKE 'user:demo%' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected seed failure'; END IF; END$$\nDELIMITER ;")
    before_failure = snapshot()
    try:
        sql(demo)
    except RuntimeError as error:
        assert "injected seed failure" in str(error), error
    else:
        raise AssertionError("expected injected failure")
    assert snapshot() == before_failure
    sql("USE rally; DROP TRIGGER rally_demo_seed_test_failure;")

    before = snapshot()
    sql(demo)
    seeded = snapshot()
    assert seeded != before
    assert sql("USE rally; SELECT origin FROM group_demo_initialization WHERE seed_key='group-demo-v1';") == "INITIAL"
    assert sql("USE rally; SELECT COUNT(*) FROM group_club WHERE name LIKE '[TEST]%' AND owner LIKE 'user:demo%';") == "5"
    assert sql("USE rally; SELECT COUNT(*) FROM member WHERE email LIKE '%@rally.test' AND id <> 'demo_other';") == "28"
    sql(demo)
    sql(schema)
    assert snapshot() == seeded, "repeated seed and schema updates may not change existing data"

    subprocess.run(["java", "-Djava.awt.headless=true", "-cp", cp,
        "com.rally.group.service.DemoDataCheck",
        f"jdbc:mysql://127.0.0.1:{port}/rally?serverTimezone=Asia/Seoul&characterEncoding=UTF-8&allowPublicKeyRetrieval=true&useSSL=false",
        str(data)], check=True, timeout=60)

    # Edits, additions, and deliberate removal of demo rows must persist, including reference time changes.
    sql("USE rally; UPDATE member SET nickname='locally edited' WHERE id='demo_new';"
        "UPDATE group_club SET name='locally renamed' WHERE owner='user:demo_owner';"
        "INSERT INTO group_club(name,region,venue,schedule_label,owner) VALUES('local test','r','v','s','user:demo_active');"
        "DELETE FROM group_saved_club WHERE actor='user:demo_active';")
    modified = snapshot()
    sql(demo)
    sql(schema)
    assert snapshot() == modified, "local test changes must survive every update"
    # An installation created before the marker must be adopted without modifying its business data.
    sql("USE rally; DELETE FROM group_demo_initialization;")
    legacy = snapshot(False)
    sql(demo)
    assert snapshot(False) == legacy
    assert sql("USE rally; SELECT origin FROM group_demo_initialization WHERE seed_key='group-demo-v1';") == "LEGACY"
    adopted = snapshot()
    sql(demo)
    assert snapshot() == adopted
    print("PASS one-time demo seed, rollback, repopulation prevention, schema updates and legacy preservation", flush=True)
    for klass in ["com.rally.group.service.ClubPermissionsCheck", "com.rally.group.service.GroupVenueCheck",
        "com.rally.group.proximity.ClubProximityCheck", "com.rally.proximity.practice.ProximityPracticeCheck"]:
        subprocess.run(["java", "-ea", "-cp", cp, klass], check=True, timeout=30)
        print("PASS", klass, flush=True)
finally:
    if run is not None:
        if verified:
            try:
                sql("SHUTDOWN;")
            except Exception:
                pass
        try:
            run.wait(timeout=10)
        except subprocess.TimeoutExpired:
            run.terminate()
            run.wait(timeout=10)
    if root.parent == temp_root and root.name.startswith("rally-phase3-mysql-"):
        shutil.rmtree(root)
