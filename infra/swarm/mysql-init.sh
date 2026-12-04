#!/usr/bin/env bash
# El punto de entrada oficial de MySQL carga este archivo en la primera inicializacion.
for par in usuarios:db_auth polizas:db_polizas denuncias:db_denuncias talleres:db_talleres; do
  esquema="${par%:*}"
  secreto="${par#*:}"
  clave=$(cat "/run/secrets/$secreto")
  [[ "$clave" =~ ^[a-f0-9]{48}$ ]] || mysql_error "Formato inesperado para $secreto"
  docker_process_sql <<SQL
CREATE DATABASE IF NOT EXISTS db_$esquema CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'app_$esquema'@'%' IDENTIFIED BY '$clave';
GRANT ALL PRIVILEGES ON db_$esquema.* TO 'app_$esquema'@'%';
SQL
done
