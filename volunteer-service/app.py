import os
from datetime import datetime, timezone
from uuid import uuid4

import boto3
from boto3.dynamodb.conditions import Key
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError
from flask import Flask, jsonify, request
from opentelemetry import trace

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 32768
dynamodb = boto3.resource(
    "dynamodb",
    region_name=os.environ.get("AWS_REGION", "us-east-1"),
    endpoint_url=os.environ.get("DYNAMODB_ENDPOINT_URL"),
    config=Config(connect_timeout=3, read_timeout=4, retries={"total_max_attempts": 2}),
)
table = dynamodb.Table(os.environ["AWS_DYNAMODB_TABLE"])
tracer = trace.get_tracer(__name__)


@app.get("/health")
def health():
    return jsonify(status="ok", service="volunteer-service")


@app.get("/ready")
def ready():
    try:
        table.load()
    except (BotoCoreError, ClientError):
        return jsonify(status="unavailable"), 503
    return jsonify(status="ready")


@app.post("/volunteers")
def register():
    data = request.get_json(silent=True)
    if not isinstance(data, dict) or any(
        not isinstance(data.get(field), str) or not data[field].strip() or len(data[field]) > 100
        for field in ("name", "email")
    ):
        return jsonify(error="Campos obrigatórios inválidos"), 400
    ngo_id = data.get("ngo_id")
    if type(ngo_id) is not int or ngo_id <= 0:
        return jsonify(error="ngo_id inválido"), 400
    item = {
        "volunteer_id": str(uuid4()),
        "name": data["name"].strip(),
        "email": data["email"].strip(),
        "ngo_id": ngo_id,
        "registered_at": datetime.now(timezone.utc).isoformat(),
    }
    try:
        with tracer.start_as_current_span("dynamodb.register_volunteer", kind=trace.SpanKind.CLIENT):
            table.put_item(Item=item)
    except (BotoCoreError, ClientError):
        app.logger.error("Falha ao registrar voluntário")
        return jsonify(error="Erro interno"), 500
    return jsonify(item), 201


@app.get("/volunteers/<int:ngo_id>")
def for_ngo(ngo_id):
    paging = {"IndexName": "by-ngo", "KeyConditionExpression": Key("ngo_id").eq(ngo_id)}
    items = []
    try:
        with tracer.start_as_current_span("dynamodb.volunteers_by_ngo", kind=trace.SpanKind.CLIENT):
            while True:
                response = table.query(**paging)
                items.extend({**item, "ngo_id": int(item["ngo_id"])} for item in response["Items"])
                last = response.get("LastEvaluatedKey")
                if last is None:
                    break
                paging["ExclusiveStartKey"] = last
    except (BotoCoreError, ClientError):
        app.logger.error("Falha ao consultar voluntários")
        return jsonify(error="Erro interno"), 500
    return jsonify(items)
