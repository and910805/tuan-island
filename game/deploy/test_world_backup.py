import json
from contextlib import closing
import hashlib
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

import world_backup as backup


class BackupModes(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="tuan-room-backup-test-")
        self.root = Path(self.temp.name).resolve()
        assert self.root.is_relative_to(Path(tempfile.gettempdir()).resolve()) and self.root.name.startswith("tuan-room-backup-test-")
        self.source = self.root / "source"
        self.source.mkdir()
        self.world = {"players": {"fixture-owner": {"coins": 257}}, "objects": {"4,5": {"type": "chest", "items": {"wood": 3}}}}
        (self.source / "world.json").write_text(json.dumps(self.world), encoding="utf-8")

    def tearDown(self):
        self.temp.cleanup()

    def export(self, name="export"):
        target = self.root / name
        backup.export_world(self.source, "fixture-room", target)
        return target

    def test_world_only_roundtrip_and_stale_lock(self):
        before = (self.source / "world.json").read_bytes()
        exported = self.export()
        meta = backup.verify(exported / "data")
        self.assertEqual((meta["format"], meta["mode"]), (2, "world-only"))
        self.assertEqual(set(meta["sha256"]), {"world/world.json"})
        restored = self.root / "restored"
        backup.restore_backup(exported / "data", restored)
        self.assertEqual((restored / "data/world/world.json").read_bytes(), before)
        self.assertEqual((self.source / "world.json").read_bytes(), before)
        self.assertTrue((self.source / "world.json.writer-lock").exists())
        self.export("second")  # Persisted native lock file is not evidence of a live writer.

    def test_held_native_style_lock_rejected_without_output(self):
        with backup.offline_world(self.source):
            with self.assertRaisesRegex(ValueError, "still running"):
                self.export()
        self.assertFalse((self.root / "export").exists())

    def test_members_or_journal_cannot_silently_be_omitted(self):
        for name in ["members.json", "members.json.bak", "members.json.admission-wal"]:
            with self.subTest(name=name):
                path = self.source / name
                path.write_text("{}", encoding="utf-8")
                with self.assertRaisesRegex(ValueError, "Member data"):
                    self.export()
                path.unlink()
                self.assertFalse((self.root / "export").exists())

    def test_no_overwrite_on_export_or_restore(self):
        exported = self.export()
        sentinel = exported / "keep.txt"
        sentinel.write_text("keep", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "already exists"):
            self.export()
        with self.assertRaisesRegex(ValueError, "already exists"):
            backup.restore_backup(exported / "data", exported)
        self.assertEqual(sentinel.read_text(), "keep")

    def test_valid_backup_generation_can_survive_corrupt_main(self):
        (self.source / "world.json.bak.staged").write_text(json.dumps(self.world))
        (self.source / "world.json").write_text("broken")
        exported = self.export()
        self.assertEqual(len(backup.verify(exported / "data")["sha256"]), 2)

    def test_all_corrupt_generations_refused(self):
        (self.source / "world.json").write_text("broken")
        with self.assertRaisesRegex(ValueError, "no readable"):
            self.export()
        self.assertFalse((self.root / "export").exists())

    def test_tampering_and_unlisted_files_refused(self):
        exported = self.export()
        (exported / "data/world/world.json").write_text("modified")
        with self.assertRaisesRegex(ValueError, "Checksum"):
            backup.verify(exported / "data")
        clean = self.export("clean")
        (clean / "data/world/extra.txt").write_text("unlisted")
        with self.assertRaisesRegex(ValueError, "do not match"):
            backup.verify(clean / "data")

    def test_mode_confusion_and_path_escape_refused(self):
        exported = self.export()
        index = exported / "data/manifest.json"
        meta = json.loads(index.read_bytes())
        meta["sha256"]["world/../../outside"] = "0" * 64
        index.write_text(json.dumps(meta))
        with self.assertRaisesRegex(ValueError, "file list"):
            backup.verify(exported / "data")
        del meta["sha256"]["world/../../outside"]
        meta["format"] = 1
        index.write_text(json.dumps(meta))
        with self.assertRaisesRegex(ValueError, "file list"):
            backup.verify(exported / "data")

    def test_changed_source_aborts_before_publish(self):
        copy = backup.copy_private
        def race(source, target):
            copy(source, target)
            if source.name == "world.json":
                source.write_text(json.dumps({"players": {}, "changed": True}))
        with patch.object(backup, "copy_private", side_effect=race):
            with self.assertRaisesRegex(ValueError, "changed"):
                self.export()
        self.assertFalse((self.root / "export").exists())

    def authenticate(self, mapping, *, owner="owner-account", version=2, accounts=None, **fields):
        roster = {"version": version, "world_name": "Test Island", "owner": owner,
                  "invite": {"digest": "", "generation": 0, "expires": 0},
                  "members": {account: {"character": character, "last_activity": 42, "name": account}
                              for account, character in mapping.items()}, **fields}
        if version == 2:
            roster["revision"] = 1
        (self.source / "members.json").write_text(json.dumps(roster), encoding="utf-8")
        database = self.root / "identity.sqlite"
        with closing(sqlite3.connect(database)) as db:
            db.executescript("CREATE TABLE servers(world TEXT); CREATE TABLE accounts(id TEXT);"
                             "INSERT INTO servers VALUES ('auth-world');")
            db.executemany("INSERT INTO accounts VALUES (?)", [(account,) for account in (mapping if accounts is None else accounts)])
            db.commit()
        return database

    def export_authenticated(self, database):
        target = self.root / "authenticated"
        backup.export_backup(self.source, database, "auth-world", target)
        return target

    def fixture_world(self, players, name="world.json"):
        (self.source / name).write_text(json.dumps({**self.world, "players": players}), encoding="utf-8")

    def test_authenticated_format_one_still_roundtrips(self):
        database = self.authenticate({"owner-account": "fixture-owner"}, version=1)
        target = self.export_authenticated(database)
        self.assertEqual(backup.verify(target / "data")["format"], 1)
        backup.restore_backup(target / "data", self.root / "auth-restored")
        self.assertTrue((self.root / "auth-restored/data/identity/identity.sqlite").exists())

    def test_current_roster_with_former_owner_and_visitor_is_accepted(self):
        mapping = {"owner-account": "fixture-owner", "new-owner": "char-new", "guest-account": "char-guest"}
        database = self.authenticate(mapping, owner="new-owner", bootstrap_owner="owner-account")
        roster_path = self.source / "members.json"
        roster = json.loads(roster_path.read_bytes())
        roster.update(version=2.0, revision=1.0)
        roster["members"]["guest-account"]["guest"] = True
        roster_path.write_text(json.dumps(roster), encoding="utf-8")
        self.fixture_world({character: {} for character in mapping.values()})
        self.assertEqual(backup.verify(self.export_authenticated(database) / "data")["format"], 1)

    def test_roster_account_missing_from_identity_db_rejected(self):
        mapping = {"owner-account": "fixture-owner", "guest-account": "char-guest"}
        database = self.authenticate(mapping, accounts=["owner-account"])
        self.fixture_world({character: {} for character in mapping.values()})
        with self.assertRaisesRegex(ValueError, "missing from the identity"):
            self.export_authenticated(database)
        self.assertFalse((self.root / "authenticated").exists())

    def test_duplicate_character_assignment_rejected(self):
        database = self.authenticate({"owner-account": "fixture-owner", "other-account": "fixture-owner"})
        with self.assertRaisesRegex(ValueError, "duplicate character"):
            self.export_authenticated(database)

    def test_single_founder_in_an_empty_world_is_accepted(self):
        database = self.authenticate({"owner-account": "char-never-entered"})
        self.fixture_world({})
        self.assertEqual(backup.verify(self.export_authenticated(database) / "data")["format"], 1)

    def test_unrelated_single_founder_and_nonempty_world_rejected(self):
        database = self.authenticate({"owner-account": "char-does-not-match"})
        with self.assertRaisesRegex(ValueError, "missing a roster character"):
            self.export_authenticated(database)

    def test_readable_primary_missing_guest_rejected_even_when_backup_has_everyone(self):
        database = self.authenticate({"owner-account": "fixture-owner", "guest-account": "char-guest"})
        self.fixture_world({"fixture-owner": {}, "char-guest": {}}, "world.json.bak")
        with self.assertRaisesRegex(ValueError, "missing a roster character"):
            self.export_authenticated(database)
        self.assertFalse((self.root / "authenticated").exists())

    def test_unreadable_primary_uses_staged_backup_before_old_backup(self):
        database = self.authenticate({"owner-account": "fixture-owner", "guest-account": "char-guest"})
        self.fixture_world({"fixture-owner": {}}, "world.json.bak")
        self.fixture_world({"fixture-owner": {}, "char-guest": {}}, "world.json.bak.staged")
        (self.source / "world.json").write_text("interrupted", encoding="utf-8")
        self.assertEqual(backup.verify(self.export_authenticated(database) / "data")["format"], 1)

    def test_unsupported_roster_version_rejected(self):
        database = self.authenticate({"owner-account": "fixture-owner"}, version=3)
        with self.assertRaisesRegex(ValueError, "roster version"):
            self.export_authenticated(database)


PLAYERS = {"players": {"fixture-owner": {"coins": 1}}}


def state(**extra):
    return json.dumps({**PLAYERS, **extra})


class SaveVersions(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="tuan-room-backup-test-")
        self.root = Path(self.temp.name).resolve()
        self.source = self.root / "source"
        self.source.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def put(self, name, text):
        (self.source / name).write_text(text, encoding="utf-8")

    def export(self, name="export"):
        target = self.root / name
        backup.export_world(self.source, "fixture-room", target)
        return target, json.loads((target / "data/manifest.json").read_text())

    def versions(self, name="export"):
        return self.export(name)[1]["save_versions"]

    def test_normal_int_version(self):
        self.put("world.json", state(version=27))
        self.assertEqual(self.versions(), {"world/world.json": 27})

    def test_missing_key_is_null_and_backup_succeeds(self):
        self.put("world.json", state())
        self.assertEqual(self.versions(), {"world/world.json": None})

    def test_malformed_json_is_null_without_failing_backup(self):
        self.put("world.json", state(version=27))
        self.put("world.json.bak", "{broken")
        target, meta = self.export()
        self.assertEqual(meta["save_versions"], {"world/world.json": 27, "world/world.json.bak": None})
        backup.verify(target / "data")

    def test_non_integer_types_are_null(self):
        for label, raw in [("bool", "true"), ("float", "27.0"), ("string", '"27"'), ("null", "null"),
                           ("list", "[27]"), ("huge-float", "1e3")]:
            with self.subTest(label=label):
                self.put("world.json", '{"players": {}, "version": %s}' % raw)
                self.assertEqual(self.versions(f"e-{label}"), {"world/world.json": None})

    def test_non_object_json_is_null(self):
        self.put("world.json", "[1, 2, 3]")
        self.put("world.json.bak", state(version=26))
        self.assertEqual(self.versions()["world/world.json"], None)

    def test_missing_main_with_staged_and_bak_records_only_archived_files(self):
        self.put("world.json.bak.staged", state(version=27))
        self.put("world.json.bak", state(version=26))
        target, meta = self.export()
        self.assertEqual(meta["save_versions"], {"world/world.json.bak": 26, "world/world.json.bak.staged": 27})
        self.assertNotIn("world/world.json", meta["save_versions"])
        self.assertEqual(set(meta["save_versions"]), set(meta["sha256"]))
        backup.verify(target / "data")

    def test_per_file_versions_differ_and_members_excluded(self):
        self.put("world.json", state(version=27))
        self.put("world.json.bak", state(version=25))
        self.put("world.json.bak.staged", state(version=26))
        database = self.root / "identity.sqlite"
        self.put("members.json", json.dumps({"version": 1, "world_name": "Test Island", "owner": "o",
            "invite": {"digest": "", "generation": 0, "expires": 0},
            "members": {"o": {"character": "fixture-owner", "name": "Owner", "last_activity": 42}}}))
        with closing(sqlite3.connect(database)) as db:
            db.executescript("CREATE TABLE servers(world TEXT); CREATE TABLE accounts(id TEXT);"
                             "INSERT INTO servers VALUES ('w'); INSERT INTO accounts VALUES ('o');")
            db.commit()
        target = self.root / "auth"
        backup.export_backup(self.source, database, "w", target)
        meta = backup.verify(target / "data")
        self.assertEqual(meta["save_versions"], {"world/world.json": 27, "world/world.json.bak": 25,
                                                 "world/world.json.bak.staged": 26})

    def test_source_mutated_after_copy_metadata_reflects_archived_bytes(self):
        self.put("world.json", state(version=27))
        copy = backup.copy_private
        before = backup.world_sources(self.source)

        def mutate_after_copy(source, target):
            copy(source, target)
            if source.name == "world.json":
                source.write_text(state(version=99), encoding="utf-8")

        # Hide the mutation from the existing consistency check to isolate the metadata source.
        with patch.object(backup, "copy_private", side_effect=mutate_after_copy), \
                patch.object(backup, "world_sources", return_value=before):
            target, meta = self.export()
        self.assertEqual(json.loads((self.source / "world.json").read_text())["version"], 99)
        self.assertEqual(meta["save_versions"], {"world/world.json": 27})
        backup.verify(target / "data")

    def test_copy_not_matching_checksum_is_not_trusted(self):
        (self.root / "world").mkdir()
        (self.root / "world/world.json").write_text(state(version=27), encoding="utf-8")
        wrong = hashlib.sha256(b"something else").hexdigest()
        self.assertEqual(backup.archived_save_versions(self.root, {"world.json": wrong}), {"world/world.json": None})
        good = hashlib.sha256((self.root / "world/world.json").read_bytes()).hexdigest()
        self.assertEqual(backup.archived_save_versions(self.root, {"world.json": good, "members.json": "x"}),
                         {"world/world.json": 27})

    def test_missing_archived_file_is_null(self):
        (self.root / "world").mkdir()
        self.assertEqual(backup.archived_save_versions(self.root, {"world.json": "0" * 64}), {"world/world.json": None})

    def test_old_manifest_without_key_verifies_and_restores(self):
        self.put("world.json", state(version=27))
        target, meta = self.export()
        index = target / "data/manifest.json"
        del meta["save_versions"]
        index.write_text(json.dumps(meta), encoding="utf-8")
        self.assertNotIn("save_versions", backup.verify(target / "data"))
        restored = self.root / "restored"
        backup.restore_backup(target / "data", restored)
        self.assertNotIn("save_versions", json.loads((restored / "data/manifest.json").read_text()))

    def test_restore_preserves_metadata_and_verify_ignores_bogus_values(self):
        self.put("world.json", state(version=27))
        target, meta = self.export()
        meta["save_versions"] = {"world/world.json": "garbage"}  # informational: verify must not care
        (target / "data/manifest.json").write_text(json.dumps(meta), encoding="utf-8")
        backup.verify(target / "data")
        restored = self.root / "restored"
        backup.restore_backup(target / "data", restored)
        self.assertEqual(json.loads((restored / "data/manifest.json").read_text())["save_versions"],
                         {"world/world.json": "garbage"})

    def test_manifest_stays_under_size_limit(self):
        for name in backup.WORLD_GENERATIONS:
            self.put(name, state(version=27))
        target, _ = self.export()
        self.assertLess((target / "data/manifest.json").stat().st_size, 8192)


if __name__ == "__main__":
    unittest.main(verbosity=2)
