#!/bin/sh
set -eu
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres <<'SQL'
CREATE ROLE ngo_app LOGIN PASSWORD 'ngo_local';
CREATE ROLE donation_app LOGIN PASSWORD 'donation_local';
CREATE DATABASE ngo_db OWNER ngo_app;
CREATE DATABASE donation_db OWNER donation_app;
SQL
for name in ngo donation; do
  { printf 'SET ROLE %s_app;\n' "$name"; cat "/sql/$name.sql"; } |
    psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "${name}_db"
done
