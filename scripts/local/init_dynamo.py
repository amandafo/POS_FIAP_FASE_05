import os
import time

import boto3
from botocore.exceptions import EndpointConnectionError

client = boto3.client("dynamodb", region_name=os.environ["AWS_REGION"], endpoint_url=os.environ["DYNAMODB_ENDPOINT_URL"])
for attempt in range(30):
    try:
        client.list_tables()
        break
    except EndpointConnectionError:
        if attempt == 29:
            raise
        time.sleep(1)
try:
    client.create_table(
        TableName="SolidaryTechVolunteers",
        AttributeDefinitions=[
            {"AttributeName": "volunteer_id", "AttributeType": "S"},
            {"AttributeName": "ngo_id", "AttributeType": "N"},
        ],
        KeySchema=[{"AttributeName": "volunteer_id", "KeyType": "HASH"}],
        GlobalSecondaryIndexes=[{
            "IndexName": "by-ngo",
            "KeySchema": [{"AttributeName": "ngo_id", "KeyType": "HASH"}],
            "Projection": {"ProjectionType": "ALL"},
        }],
        BillingMode="PAY_PER_REQUEST",
    )
except client.exceptions.ResourceInUseException:
    pass
client.get_waiter("table_exists").wait(TableName="SolidaryTechVolunteers")
