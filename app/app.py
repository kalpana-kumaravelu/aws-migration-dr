import os
import psycopg2
from psycopg2 import errors
from flask import Flask, request, redirect, render_template_string

app = Flask(__name__)


def get_conn():
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        port=os.environ.get("DB_PORT", "5432"),
        dbname=os.environ.get("DB_NAME", "assetdb"),
        user=os.environ.get("DB_USER", "appuser"),
        password=os.environ["DB_PASSWORD"],
    )


def run(sql, params=(), fetch=False):
    conn = get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params)
            rows = cur.fetchall() if fetch else None
        conn.commit()
        return rows
    finally:
        conn.close()


PAGE = """
<h1>IT Asset Tracker</h1>
<p>Total assets: {{ total }} (showing first 50)</p>
{% if error %}<p style="color:red">{{ error }}</p>{% endif %}
<form method="post" action="/add">
  <input name="hostname" placeholder="hostname" required>
  <input name="owner" placeholder="owner" required>
  <select name="status">
    <option>active</option><option>maintenance</option><option>retired</option>
  </select>
  <input name="location" placeholder="location" required>
  <button>Add</button>
</form>
<br>
<table border="1" cellpadding="4">
  <tr><th>ID</th><th>Hostname</th><th>Owner</th><th>Status</th><th>Location</th><th>Actions</th></tr>
  {% for a in assets %}
  <tr>
    <td>{{ a[0] }}</td><td>{{ a[1] }}</td><td>{{ a[2] }}</td><td>{{ a[3] }}</td><td>{{ a[4] }}</td>
    <td>
      <a href="/edit/{{ a[0] }}">Edit</a>
      <form method="post" action="/delete/{{ a[0] }}" style="display:inline">
        <button>Delete</button>
      </form>
    </td>
  </tr>
  {% endfor %}
</table>
"""

EDIT = """
<h1>Edit asset {{ a[0] }}</h1>
<form method="post">
  <input name="hostname" value="{{ a[1] }}" required>
  <input name="owner" value="{{ a[2] }}" required>
  <select name="status">
    {% for s in ["active", "maintenance", "retired"] %}
    <option {% if s == a[3] %}selected{% endif %}>{{ s }}</option>
    {% endfor %}
  </select>
  <input name="location" value="{{ a[4] }}" required>
  <button>Save</button>
</form>
<p><a href="/">Back</a></p>
"""


def render_index(error=None):
    assets = run("SELECT id, hostname, owner, status, location FROM assets ORDER BY id LIMIT 50", fetch=True)
    total = run("SELECT count(*) FROM assets", fetch=True)[0][0]
    return render_template_string(PAGE, assets=assets, total=total, error=error)


@app.route("/")
def index():
    return render_index()


@app.route("/add", methods=["POST"])
def add():
    f = request.form
    try:
        run("INSERT INTO assets (hostname, owner, status, location) VALUES (%s, %s, %s, %s)",
            (f["hostname"], f["owner"], f["status"], f["location"]))
    except errors.UniqueViolation:
        return render_index(error="That hostname already exists."), 400
    return redirect("/")


@app.route("/edit/<int:asset_id>", methods=["GET", "POST"])
def edit(asset_id):
    if request.method == "POST":
        f = request.form
        try:
            run("UPDATE assets SET hostname=%s, owner=%s, status=%s, location=%s WHERE id=%s",
                (f["hostname"], f["owner"], f["status"], f["location"], asset_id))
        except errors.UniqueViolation:
            return "That hostname already exists.", 400
        return redirect("/")
    rows = run("SELECT id, hostname, owner, status, location FROM assets WHERE id=%s", (asset_id,), fetch=True)
    if not rows:
        return "Not found", 404
    return render_template_string(EDIT, a=rows[0])


@app.route("/delete/<int:asset_id>", methods=["POST"])
def delete(asset_id):
    run("DELETE FROM assets WHERE id=%s", (asset_id,))
    return redirect("/")


@app.route("/health")
def health():
    count = run("SELECT count(*) FROM assets", fetch=True)[0][0]
    return {"status": "ok", "records": count}


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
    
    # pipeline test