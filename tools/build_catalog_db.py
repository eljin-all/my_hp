"""Builds the prebuilt SQLite catalog from CSV sources.

Usage:
    python tools/build_catalog_db.py

Reads assets/databases/{diseases,traumas,activities,foods,habits,...}.csv
and writes assets/databases/catalog.db. The CSV files have no header row; the
first line is already data. This script is only needed when the catalog
sources change; the app ships the generated catalog.db as an asset.
"""

from __future__ import annotations

import os
import sqlite3

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(ROOT, "assets", "databases")
DB_PATH = os.path.join(DATA_DIR, "catalog.db")

REFERENCE_TABLES = {
    "habits": "habits.csv",
    "skin_conditions": "skin_conditions.csv",
    "dental_conditions": "dental_conditions.csv",
    "lab_tests": "lab_tests.csv",
    "vaccinations": "vaccinations.csv",
    "doctor_visits": "doctor_visits.csv",
}


def norm(value: str) -> str:
    return value.strip().lower().replace("ё", "е")


def read_rows(name: str):
    path = os.path.join(DATA_DIR, name)
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip().lstrip("\ufeff")
            if not line:
                continue
            yield [part.strip() for part in line.split(";")]


def main() -> None:
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)
    con = sqlite3.connect(DB_PATH)
    cur = con.cursor()
    cur.executescript(
        """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE diseases (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          name_lower TEXT NOT NULL,
          code_lower TEXT NOT NULL,
          gender TEXT NOT NULL DEFAULT '',
          hp INTEGER NOT NULL,
          system TEXT NOT NULL
        );
        CREATE TABLE traumas (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          name_lower TEXT NOT NULL,
          minus_hp INTEGER NOT NULL,
          scale_type INTEGER NOT NULL,
          system TEXT NOT NULL
        );
        CREATE TABLE activities (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          name_lower TEXT NOT NULL,
          hp INTEGER NOT NULL
        );
        CREATE TABLE foods (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          name_lower TEXT NOT NULL,
          category TEXT NOT NULL,
          category_lower TEXT NOT NULL,
          kcal REAL NOT NULL,
          protein REAL NOT NULL,
          fat REAL NOT NULL,
          carbs REAL NOT NULL,
          note TEXT NOT NULL DEFAULT ''
        );
        """
    )
    for table in REFERENCE_TABLES:
        cur.execute(
            f"""
            CREATE TABLE {table} (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL,
              name_lower TEXT NOT NULL,
              category TEXT NOT NULL,
              category_lower TEXT NOT NULL,
              description TEXT NOT NULL,
              description_lower TEXT NOT NULL,
              details TEXT NOT NULL DEFAULT '',
              note TEXT NOT NULL DEFAULT ''
            )
            """
        )

    cur.executescript(
        """
        CREATE INDEX idx_diseases_system ON diseases(system);
        CREATE INDEX idx_diseases_name_lower ON diseases(name_lower);
        CREATE INDEX idx_diseases_code_lower ON diseases(code_lower);
        CREATE INDEX idx_diseases_gender ON diseases(gender);
        CREATE INDEX idx_traumas_system ON traumas(system);
        CREATE INDEX idx_traumas_name_lower ON traumas(name_lower);
        CREATE INDEX idx_activities_name_lower ON activities(name_lower);
        CREATE INDEX idx_foods_name_lower ON foods(name_lower);
        CREATE INDEX idx_foods_category ON foods(category);
        """
    )
    for table in REFERENCE_TABLES:
        cur.execute(f"CREATE INDEX idx_{table}_name_lower ON {table}(name_lower)")
        cur.execute(f"CREATE INDEX idx_{table}_category ON {table}(category)")

    cur.execute("INSERT INTO meta(key, value) VALUES('version', '3')")

    counts = {
        "diseases": 0,
        "traumas": 0,
        "activities": 0,
        "foods": 0,
        **{table: 0 for table in REFERENCE_TABLES},
    }

    for parts in read_rows("diseases.csv"):
        if len(parts) < 4:
            continue
        disease_id, name, hp, system = parts[0], parts[1], int(parts[2]), parts[3]
        gender = "f" if disease_id.endswith("_f") else ("m" if disease_id.endswith("_m") else "")
        cur.execute(
            "INSERT OR REPLACE INTO diseases"
            "(id,name,name_lower,code_lower,gender,hp,system) VALUES(?,?,?,?,?,?,?)",
            (disease_id, name, norm(name), disease_id.lower(), gender, hp, system),
        )
        counts["diseases"] += 1

    for parts in read_rows("traumas.csv"):
        if len(parts) < 4:
            continue
        trauma_id, name, minus_hp, scale_type = (
            int(parts[0]),
            parts[1],
            int(parts[2]),
            int(parts[3]),
        )
        system = parts[4].lower() if len(parts) > 4 else ""
        cur.execute(
            "INSERT OR REPLACE INTO traumas"
            "(id,name,name_lower,minus_hp,scale_type,system) VALUES(?,?,?,?,?,?)",
            (trauma_id, name, norm(name), minus_hp, scale_type, system),
        )
        counts["traumas"] += 1

    for parts in read_rows("activities.csv"):
        if len(parts) < 3:
            continue
        activity_id, name, hp = int(parts[0]), parts[1], int(parts[2])
        cur.execute(
            "INSERT OR REPLACE INTO activities(id,name,name_lower,hp) VALUES(?,?,?,?)",
            (activity_id, name, norm(name), hp),
        )
        counts["activities"] += 1

    def num(value: str) -> float:
        return float(value.replace(",", "."))

    for parts in read_rows("foods.csv"):
        if len(parts) < 8:
            continue
        food_id = int(parts[0])
        name = parts[1]
        note = parts[7] if len(parts) > 7 else ""
        cur.execute(
            "INSERT OR REPLACE INTO foods"
            "(id,name,name_lower,category,category_lower,kcal,protein,fat,carbs,note) "
            "VALUES(?,?,?,?,?,?,?,?,?,?)",
            (
                food_id,
                name,
                norm(name),
                parts[2],
                norm(parts[2]),
                num(parts[3]),
                num(parts[4]),
                num(parts[5]),
                num(parts[6]),
                note,
            ),
        )
        counts["foods"] += 1

    for table, filename in REFERENCE_TABLES.items():
        for parts in read_rows(filename):
            if len(parts) < 5:
                continue
            item_id = int(parts[0])
            name = parts[1]
            category = parts[2]
            description = parts[3]
            details = parts[4] if len(parts) > 4 else ""
            note = parts[5] if len(parts) > 5 else ""
            cur.execute(
                f"INSERT OR REPLACE INTO {table}"
                "(id,name,name_lower,category,category_lower,description,description_lower,details,note) "
                "VALUES(?,?,?,?,?,?,?,?,?)",
                (
                    item_id,
                    name,
                    norm(name),
                    category,
                    norm(category),
                    description,
                    norm(description),
                    details,
                    note,
                ),
            )
            counts[table] += 1

    con.commit()
    con.execute("VACUUM")
    con.close()
    print("catalog.db:", os.path.getsize(DB_PATH), "bytes", counts)


if __name__ == "__main__":
    main()
