#!/bin/bash
set -euo pipefail

STACK_DIR=/home/ubuntu/observability-hub
BACKUP_DIR=/tmp/obs-backup
NETCUP_USER=cristo
NETCUP_HOST=152.53.89.252
NETCUP_PATH=/home/cristo/backups/observability
SSH_KEY=/home/ubuntu/.ssh/id_ed25519
SSH_OPTS="-i $SSH_KEY -o StrictHostKeyChecking=no"
DATE=$(date +%Y-%m-%d)
KEEP_WEEKS=4

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

mkdir -p "$BACKUP_DIR"
log "Iniciando backup semanal — $DATE"

# Detener solo los servicios de datos para backup consistente
log "Pausando servicios de datos..."
cd "$STACK_DIR"
sudo docker compose stop prometheus loki

# Backup Prometheus TSDB
log "Backup Prometheus..."
sudo docker run --rm \
  -v observability-hub_prometheus_data:/data:ro \
  -v "$BACKUP_DIR":/backup \
  alpine tar czf /backup/prometheus-"$DATE".tar.gz -C /data .

# Backup Loki
log "Backup Loki..."
sudo docker run --rm \
  -v observability-hub_loki_data:/data:ro \
  -v "$BACKUP_DIR":/backup \
  alpine tar czf /backup/loki-"$DATE".tar.gz -C /data .

# Backup Grafana via pg_dump (más limpio que volumen raw)
log "Backup Grafana DB..."
sudo docker exec postgres pg_dump -U grafana grafana | gzip > "$BACKUP_DIR"/grafana-db-"$DATE".sql.gz

# Restaurar stack
log "Reiniciando servicios..."
sudo docker compose start prometheus loki
log "Stack restaurado"

# Crear directorio remoto
ssh $SSH_OPTS "$NETCUP_USER@$NETCUP_HOST" "mkdir -p /home/cristo/backups/observability"

# Enviar al Netcup
log "Enviando al Netcup..."
rsync -avz -e "ssh $SSH_OPTS" --remove-source-files "$BACKUP_DIR/" "$NETCUP_USER@$NETCUP_HOST:/home/cristo/backups/observability/"

# Rotar — conservar solo las últimas KEEP_WEEKS semanas
log "Rotando backups antiguos (keep: $KEEP_WEEKS semanas)..."
ssh $SSH_OPTS "$NETCUP_USER@$NETCUP_HOST" "bash -s" << EOF
cd ~/backups/observability
ls -t prometheus-*.tar.gz 2>/dev/null | tail -n +$((KEEP_WEEKS + 1)) | xargs -r rm -v
ls -t loki-*.tar.gz 2>/dev/null | tail -n +$((KEEP_WEEKS + 1)) | xargs -r rm -v
ls -t grafana-db-*.sql.gz 2>/dev/null | tail -n +$((KEEP_WEEKS + 1)) | xargs -r rm -v
EOF

rmdir "$BACKUP_DIR" 2>/dev/null || true
log "Backup completado — $NETCUP_HOST:~/backups/observability/"
