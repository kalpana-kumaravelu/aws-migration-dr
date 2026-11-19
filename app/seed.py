import os
import psycopg2

OWNERS = ["alice", "bob", "carol", "dave", "erin", "frank", "grace", "heidi"]
STATUSES = ["active", "active", "active", "maintenance", "retired"]
LOCATIONS = ["Phoenix", "Dallas", "Chicago", "Atlanta", "Denver"]

rows = [
    (f"srv-{i:04d}", OWNERS[i % len(OWNERS)], STATUSES[i % len(STATUSES)], LOCATIONS[i % len(LOCATIONS)])
    for i in range(1, 1001)
]

conn = psycopg2.connect(
    host=os.environ.get("DB_HOST", "localhost"),
    port=os.environ.get("DB_PORT", "5432"),
    dbname=os.environ.get("DB_NAME", "assetdb"),
    user=os.environ.get("DB_USER", "appuser"),
    password=os.environ["DB_PASSWORD"],
)
with conn, conn.cursor() as cur:
    cur.execute("TRUNCATE assets RESTART IDENTITY")
    cur.executemany(
        "INSERT INTO assets (hostname, owner, status, location) VALUES (%s, %s, %s, %s)",
        rows,
    )
conn.close()
print("Loaded", len(rows), "records")