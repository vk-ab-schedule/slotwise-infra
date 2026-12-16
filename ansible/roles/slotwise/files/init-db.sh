#!/bin/sh
set -eu
psql -v ON_ERROR_STOP=1 --username postgres --dbname slotwise <<'SQL'
\getenv app_password SLOTWISE_DB_PASSWORD
CREATE ROLE slotwise LOGIN PASSWORD :'app_password';
ALTER DATABASE slotwise OWNER TO slotwise;
SQL
