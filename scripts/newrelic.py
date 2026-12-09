#!/usr/bin/env python3
import argparse
import json
import os
import re
import urllib.error
import urllib.request


def graphql(query):
    request = urllib.request.Request(
        endpoint, json.dumps({"query": query}).encode(),
        {"API-Key": api_key, "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            result = json.load(response)
    except urllib.error.HTTPError as error:
        raise SystemExit(f"NerdGraph respondeu HTTP {error.code}.") from None
    if result.get("errors"):
        raise SystemExit("; ".join(item["message"] for item in result["errors"]))
    return result["data"]


def nrql(statement):
    data = graphql(f"{{actor{{account(id:{account}){{nrql(query:{json.dumps(statement)}){{results}}}}}}}}")
    return data["actor"]["account"]["nrql"]["results"]


parser = argparse.ArgumentParser()
parser.add_argument("--trace-id", help="Confere o trace de uma doação e seus spans.")
parser.add_argument("--policy-id", type=int, help="Configura uma condição de anomalia em política existente.")
parser.add_argument("--configure", action="store_true", help="Cria ou reutiliza a política SolidaryTech e configura a anomalia.")
args = parser.parse_args()
api_key = os.getenv("NEW_RELIC_USER_API_KEY")
account = int(os.getenv("NEW_RELIC_ACCOUNT_ID", "0"))
endpoint = os.getenv("NEW_RELIC_GRAPHQL_ENDPOINT", "https://api.newrelic.com/graphql")
if not api_key or account <= 0:
    parser.error("Informe NEW_RELIC_USER_API_KEY e NEW_RELIC_ACCOUNT_ID no ambiente.")
if endpoint not in ("https://api.newrelic.com/graphql", "https://api.eu.newrelic.com/graphql"):
    parser.error("Use um endpoint oficial do New Relic.")
if not args.trace_id and not args.policy_id and not args.configure:
    parser.error("Informe --trace-id, --policy-id ou --configure.")

if args.trace_id:
    if not re.fullmatch("[0-9a-f]{32}", args.trace_id):
        parser.error("O trace ID deve ter 32 caracteres hexadecimais.")
    spans = nrql(f"FROM Span SELECT count(*) WHERE trace.id = '{args.trace_id}' FACET name SINCE 24 hours ago LIMIT MAX")
    print(json.dumps({"trace_id": args.trace_id, "spans": spans}, indent=2))
    if not spans:
        raise SystemExit("O New Relic ainda não retornou spans para esse trace.")

if args.policy_id or args.configure:
    label = "SolidaryTech | Anomalia de latência nas doações"
    filter_ = (
        "WHERE service.name = 'donation-service' "
        "AND (http.request.method = 'POST' OR http.method = 'POST') "
        "AND (url.path = '/donations' OR http.target = '/donations')"
    )
    sample = nrql(f"FROM Span SELECT count(*) {filter_} SINCE 2 hours ago")
    if not sample or not sample[0].get("count"):
        raise SystemExit("A consulta não encontrou spans recentes de POST /donations.")
    policy_id = args.policy_id
    if policy_id is None:
        name = "SolidaryTech"
        data = graphql(f"""
        {{ actor {{ account(id: {account}) {{ alerts {{
          policiesSearch(searchCriteria: {{name: {json.dumps(name)}}}) {{ policies {{ id name }} }}
        }} }} }} }}
        """)
        policies = data["actor"]["account"]["alerts"]["policiesSearch"]["policies"]
        if len(policies) > 1:
            raise SystemExit("Há políticas SolidaryTech duplicadas. Selecione --policy-id.")
        if not policies:
            data = graphql(f"""
            mutation {{
              alertsPolicyCreate(accountId: {account}, policy: {{
                name: {json.dumps(name)}, incidentPreference: PER_CONDITION
              }}) {{ id name }}
            }}
            """)
            policies = [data["alertsPolicyCreate"]]
        policy_id = int(policies[0]["id"])
    data = graphql(f"""
    {{ actor {{ account(id: {account}) {{ alerts {{
       nrqlConditionsSearch(searchCriteria: {{policyId: {policy_id}}}) {{
           nrqlConditions {{ id name type enabled }}
       }}
    }} }} }} }}
    """)
    found = data["actor"]["account"]["alerts"]["nrqlConditionsSearch"]["nrqlConditions"]
    existing = [item for item in found if item["name"] == label]
    if existing:
        if len(existing) != 1 or existing[0]["type"] != "BASELINE" or not existing[0]["enabled"]:
            raise SystemExit("Revise a condição existente da política SolidaryTech.")
        print(json.dumps({"status": "exists", "condition": existing[0]}))
    else:
        query = f"FROM Span SELECT percentile(duration.ms, 95) {filter_}"
        created = graphql(f"""
        mutation {{
          alertsNrqlConditionBaselineCreate(accountId: {account}, policyId: {policy_id}, condition: {{
             name: {json.dumps(label)} enabled: true baselineDirection: UPPER_ONLY
             nrql: {{ query: {json.dumps(query)} }}
             signal: {{aggregationWindow: 60, aggregationMethod: EVENT_FLOW, aggregationDelay: 120}}
             terms: {{threshold: 3, thresholdDuration: 300, thresholdOccurrences: ALL, operator: ABOVE, priority: CRITICAL}}
             violationTimeLimitSeconds: 259200
          }}) {{ id name baselineDirection }}
        }}
        """)["alertsNrqlConditionBaselineCreate"]
        print(json.dumps({"status": "created", "condition": created}))
