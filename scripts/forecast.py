#!/usr/bin/env python3
import argparse
from decimal import Decimal

HOURS = Decimal("730")
# Quantities include both regions. The AWS Price List URLs are in docs/FINOPS.md.
LINES = (
    ("EKS em suporte padrão", "0.10", "2", "hour"),
    ("EC2 t3.medium Linux", "0.0416", "3", "hour"),
    ("NAT Gateway", "0.045", "2", "hour"),
    ("IPv4 dos NAT Gateways", "0.005", "2", "hour"),
    ("RDS PostgreSQL db.t3.micro Single-AZ", "0.018", "2", "hour"),
    ("Armazenamento RDS gp3", "0.115", "40", "month"),
    ("Volumes EBS gp3 dos nós", "0.08", "60", "month"),
    ("Processamento NAT, GB", "0.045", "10", "month"),
    ("Transferência entre regiões, GB", "0.02", "5", "month"),
    ("SQS Standard, um milhão de pedidos", "0.40", "1", "month"),
    ("DynamoDB, milhões de escritas regionais replicadas", "0.625", "2", "month"),
    ("DynamoDB, milhões de leituras", "0.125", "2", "month"),
    ("DynamoDB, armazenamento em GB", "0.25", "2", "month"),
    ("DynamoDB, recuperação pontual em GB", "0.20", "2", "month"),
    ("ECR, armazenamento em GB", "0.10", "2", "month"),
    ("S3 Standard, estado em GB", "0.023", "1", "month"),
)
parser = argparse.ArgumentParser()
parser.add_argument("--lab-hours", default="4", type=Decimal)
args = parser.parse_args()
if not 0 < args.lab_hours <= HOURS:
    parser.error("Informe uma janela maior que zero e menor ou igual a 730 horas.")
total = Decimal(0)
fixed = Decimal(0)
print("| Serviço | Produção USD/mês |")
print("| --- | ---: |")
for name, unit_price, quantity, billing in LINES:
    base = Decimal(unit_price) * Decimal(quantity)
    value = base * HOURS if billing == "hour" else base
    fixed += base if billing == "hour" else Decimal(0)
    total += value
    print(f"| {name} | {value:.2f} |")
print(f"| Total estimado | {total:.2f} |")
print(f"Componentes horários dos dois ambientes: USD {fixed:.4f}/h.")
lab_fixed = fixed - Decimal("0.0416")
print(f"Janela de {args.lab_hours} horas com um nó por região: USD {lab_fixed * args.lab_hours:.2f} em componentes horários.")
print("Armazenamento e tráfego da janela dependem do tempo de retenção e do volume medido.")
