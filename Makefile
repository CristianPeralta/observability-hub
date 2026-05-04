.PHONY: up down restart logs status reload-prometheus

up:
	docker compose up -d

down:
	docker compose down

restart:
	docker compose restart

logs:
	docker compose logs -f --tail=100

status:
	docker compose ps

# Recargar config de Prometheus sin reiniciar el contenedor
reload-prometheus:
	curl -s -X POST http://localhost:9090/-/reload && echo "Prometheus recargado"
