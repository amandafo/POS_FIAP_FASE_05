#!/bin/sh
set -eu
psql -v ON_ERROR_STOP=1 --set=ngo_password="$NGO_PASSWORD" --set=donation_password="$DONATION_PASSWORD" <<'SQL'
SELECT format('CREATE ROLE ngo_app LOGIN') WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname='ngo_app') \gexec
SELECT format('CREATE ROLE donation_app LOGIN') WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname='donation_app') \gexec
ALTER ROLE ngo_app PASSWORD :'ngo_password';
ALTER ROLE donation_app PASSWORD :'donation_password';
GRANT ngo_app, donation_app TO solidary_admin;
SELECT 'CREATE DATABASE ngo_db OWNER ngo_app' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname='ngo_db') \gexec
SELECT 'CREATE DATABASE donation_db OWNER donation_app' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname='donation_db') \gexec
SQL
for pair in ngo:ngos donation:donations; do
  owner=${pair%:*}; file=${pair#*:}
  { printf 'SET ROLE %s_app;\n' "$owner"; cat "/sql/$file.sql"; } |
    psql -v ON_ERROR_STOP=1 -d "${owner}_db"
done
