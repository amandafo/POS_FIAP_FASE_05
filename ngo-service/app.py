import os

from flask import Flask, jsonify, request
from opentelemetry import trace
from psycopg2 import Error, IntegrityError
from psycopg2.extras import RealDictCursor
from psycopg2.pool import ThreadedConnectionPool

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 32768
pool = ThreadedConnectionPool(1, 8, dsn=os.environ["DATABASE_URL"], connect_timeout=4)
tracer = trace.get_tracer(__name__)


@app.get("/health")
def health():
    return jsonify(status="ok", service="ngo-service")


@app.get("/ready")
def ready():
    try:
        conn = pool.getconn()
        try:
            with conn, conn.cursor() as cursor:
                cursor.execute("SELECT 1")
        finally:
            pool.putconn(conn)
    except Error:
        return jsonify(status="unavailable"), 503
    return jsonify(status="ready")


@app.post("/ngos")
def create_ngo():
    fields = ("name", "email", "cause", "city")
    data = request.get_json(silent=True)
    if not isinstance(data, dict) or any(
        not isinstance(data.get(field), str) or not data[field].strip() or len(data[field]) > 100
        for field in fields
    ):
        return jsonify(error="Campos obrigatórios inválidos"), 400
    try:
        conn = pool.getconn()
        try:
            with tracer.start_as_current_span("postgres.create_ngo", kind=trace.SpanKind.CLIENT):
                with conn, conn.cursor(cursor_factory=RealDictCursor) as cursor:
                    cursor.execute(
                        "INSERT INTO ngos (name, email, cause, city) VALUES (%s, %s, %s, %s) RETURNING *",
                        tuple(data[field].strip() for field in fields),
                    )
                    ngo = cursor.fetchone()
        finally:
            pool.putconn(conn)
    except IntegrityError:
        return jsonify(error="E-mail já cadastrado"), 409
    except Error:
        app.logger.error("Falha ao criar ONG")
        return jsonify(error="Erro interno"), 500
    return jsonify(ngo), 201


@app.get("/ngos")
def list_ngos():
    try:
        conn = pool.getconn()
        try:
            with tracer.start_as_current_span("postgres.list_ngos", kind=trace.SpanKind.CLIENT):
                with conn, conn.cursor(cursor_factory=RealDictCursor) as cursor:
                    cursor.execute("SELECT * FROM ngos ORDER BY id DESC")
                    ngos = cursor.fetchall()
        finally:
            pool.putconn(conn)
    except Error:
        app.logger.error("Falha ao listar ONGs")
        return jsonify(error="Erro interno"), 500
    return jsonify(ngos)
