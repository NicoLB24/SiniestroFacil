# SiniestroFácil · Evaluación Final Transversal

JVY0101 · Java: Diseño y Construcción de Soluciones Nativas en Nube · Duoc UC · Sección 006D

**Integrantes:** Nicolás López · Pablo Velásquez

Repositorio de la entrega: https://github.com/NicoLB24/SiniestroFacil. Versiones: EP2 en el tag `v1.0.0`, EP3 en `v2.0.0` y entrega final (EFT) en `v3.0.0`.

El asegurado ingresa una denuncia y recibe un folio con estado **RECIBIDA**. El procesamiento continúa en segundo plano: si la póliza corresponde al vehículo, estaba vigente en la fecha del siniestro y hay capacidad, la denuncia pasa a **TALLER_ASIGNADO**; si la póliza no existe, es de otro vehículo o no cubría esa fecha, pasa a **RECHAZADA** con el motivo; si no hay capacidad queda **PENDIENTE_TALLER** y la cola reintenta.

## Contenido del repositorio

| Carpeta | Qué contiene | Indicador |
|---|---|---|
| [ms-auth-usuarios](ms-auth-usuarios) · 8081 | Login, JWT, usuarios y roles. `Dockerfile` | IE1 |
| [ms-polizas](ms-polizas) · 8082 | Pólizas, coberturas y vigencia. `Dockerfile` | IE1 |
| [ms-denuncias](ms-denuncias) · 8083 | Denuncias, folio, bandeja de eventos y **productor SQS**. `Dockerfile` | IE1, IE14 |
| [ms-talleres](ms-talleres) · 8084 | Talleres, asignaciones y recepción. `Dockerfile` | IE1 |
| [docker-compose.yml](docker-compose.yml) | Entorno local: MySQL + 4 microservicios | IE2 |
| [infra/swarm](infra/swarm) | Stack de Docker Swarm, scripts de manager/worker, router nginx e inicialización de MySQL | IE3, IE7, IE8 |
| [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml) | Pipeline: build, test, provisión AWS, imágenes ECR, despliegue Swarm y prueba cloud | IE4, IE5, IE6 |
| [infra/aws](infra/aws) | CloudFormation (EC2, ECR, SQS + DLQ, Lambda, API Gateway) y scripts de provisión/despliegue | IE5, IE11, IE12 |
| [serverless](serverless) | Funciones Lambda: consumidora SQS, autorizador y proxy del API Gateway | IE10, IE13 |
| [scripts](scripts) | Prueba de punta a punta y escalado con carga | IE8, IE15 |
| [postman](postman) | Colección local (EV2) y colección del API Gateway (EV3) | IE2, IE12 |
| [docs](docs) | Diagrama final de arquitectura (draw.io + PNG), diagrama original de la EP1 y guía de AWS Academy | — |

## Arquitectura

![Diagrama final de arquitectura](docs/diagrama-arquitectura-final.png)

Fuente editable en draw.io: [docs/diagrama-arquitectura-final.drawio](docs/diagrama-arquitectura-final.drawio) (abrir en https://app.diagrams.net). El diseño original de la EP1 se conserva en [docs/diagrama-arquitectura-ep1.png](docs/diagrama-arquitectura-ep1.png). Diferencias entre el diseño y lo implementado:

- **Service Registry (Eureka):** no se agregó porque el DNS interno de Docker Swarm resuelve cada servicio por su nombre y reparte entre sus réplicas.
- **Circuit Breaker:** la resiliencia se resolvió con timeouts cortos en las llamadas REST (2 s de conexión, 3 s de lectura), respuesta 503 cuando un servicio no está disponible, y reintentos de SQS con DLQ en vez de una librería como Resilience4j.
- **Despliegue:** se agregaron Docker Swarm, ECR, CloudFormation y GitHub Actions, que no formaban parte del diagrama de la EP1.

Resumen del flujo:

    Cliente HTTPS → API Gateway (HTTP API) → Lambda autorizadora + Lambda proxy → router nginx (Swarm, IP privada)
                                                                                    ├─ ms-auth-usuarios
                                                                                    ├─ ms-polizas
                                                                                    ├─ ms-talleres
                                                                                    └─ ms-denuncias ──► SQS denuncias ──► Lambda consumidora
                                                                                                          │ (5 intentos)        │
                                                                                                          ▼                     ▼
                                                                                                         DLQ        procesador ms-denuncias → pólizas y talleres

- **Database per service:** un esquema MySQL y un usuario distinto por microservicio (`db_usuarios`, `db_polizas`, `db_denuncias`, `db_talleres`), con migraciones Flyway.
- **Productor confiable:** la denuncia y su evento se guardan en la misma transacción (tabla `denuncia_eventos`); un proceso programado los publica en SQS y los borra al recibir el acuse.
- **Consumidor idempotente:** SQS puede entregar dos veces, por eso el procesador compara el folio y ms-talleres devuelve la asignación existente.
- **Backend protegido:** las EC2 no aceptan tráfico desde Internet. Sólo las Lambdas (grupo de seguridad propio) llegan al puerto 8080 del router. Las rutas de negocio exigen JWT y se filtran por rol; la ruta del procesador no se publica en el gateway.

## Correcciones aplicadas según la retroalimentación

| Evaluación | Observación del docente | Qué se cambió |
|---|---|---|
| EP1 | Con SQS no hay "acoplamiento cero": sigue existiendo dependencia del evento y su contrato. | El diagrama final y esta documentación hablan de **bajo acoplamiento**: productor y consumidor sólo comparten el contrato `{version, tipo, denunciaId, folio}`, versionado con el campo `version`. El consumidor rechaza eventos de otro tipo o versión. |
| EP2 | Validar que la póliza corresponda al vehículo de la denuncia; antes sólo se revisaba que existiera y estuviera vigente. | [ProcesadorDenunciasService](ms-denuncias/src/main/java/cl/duoc/siniestrofacil/denuncias/service/ProcesadorDenunciasService.java) compara la patente de la póliza con la de la denuncia, sin distinguir mayúsculas ni guiones. Si no coinciden, la denuncia queda RECHAZADA con el motivo "no cubre el vehículo patente ...". Pruebas en [ProcesadorDenunciasServiceTest](ms-denuncias/src/test/java/cl/duoc/siniestrofacil/denuncias/ProcesadorDenunciasServiceTest.java). |
| EP3 | Mostrar un mismo folio pasando de RECIBIDA a TALLER_ASIGNADO, y qué ocurre cuando la póliza no cubre el siniestro. | La vigencia ahora se evalúa **en la fecha del siniestro** y no en la de hoy: `GET /api/v1/polizas/numero/{n}/vigencia?fecha=AAAA-MM-DD`. La colección del gateway agrega los casos 10 a 13 (póliza de otro vehículo y siniestro fuera de la vigencia), y [scripts/prueba-e2e.py](scripts/prueba-e2e.py) verifica los dos rechazos con su motivo. Ver evidencias abajo. |

## Evidencias

- **Ejecución completa de GitHub Actions** (build, test, provisión AWS, imágenes en ECR, despliegue en Swarm y prueba HTTPS → SQS → Lambda): https://github.com/NicoLB24/SiniestroFacil/actions/runs/47368405252
- **Despliegue en AWS en la entrega final:** el curso del AWS Academy Learner Lab terminó y ya no permite iniciar el laboratorio, por lo que la variable `AWS_DEPLOY_ENABLED` quedó en `false` y el job `despliegue` aparece como omitido en las ejecuciones de `main` de la EFT. Los jobs de build, pruebas y Docker Compose siguen ejecutándose, y la evidencia del despliegue en AWS es la ejecución completa enlazada arriba (EP3).
- **Recorrido de un mismo folio:** la prueba [scripts/prueba-e2e.py](scripts/prueba-e2e.py) imprime `SF-...: RECIBIDA -> TALLER_ASIGNADO` para la denuncia válida, y `RECIBIDA -> RECHAZADA` con el motivo para la póliza inexistente, la póliza de otro vehículo y el siniestro fuera de la vigencia. Se ejecuta en el job `integracion` (Docker Compose) y en el paso final del job `despliegue` (AWS).
- **Postman:** en la colección del gateway, los pasos 05 → 06 muestran un mismo folio pasar de RECIBIDA a TALLER_ASIGNADO; los pasos 10 → 13 muestran los rechazos por cobertura.

## 1. Ejecutar con Docker en local

Requisitos: Docker Desktop (contenedores Linux, ~4 GB de RAM asignados) y Python 3 para la prueba automática.

```bash
git clone https://github.com/NicoLB24/SiniestroFacil.git
cd SiniestroFacil
docker compose up --build --wait --wait-timeout 300
docker compose ps
python scripts/prueba-e2e.py
```

- Swagger por servicio: `http://localhost:8081/swagger-ui.html` (8082, 8083, 8084 igual).
- Salud: `http://localhost:808X/actuator/health`.
- Postman: [colección local](postman/SiniestroFacil.postman_collection.json). Usuarios de prueba: `juan.perez@mail.cl` / `Clave123` (asegurado), `admin@siniestrofacil.cl` / `Admin123`.
- En local no hay SQS: el procesador se dispara con `POST http://localhost:8083/api/v1/procesador/denuncias/{id}`.
- Apagar: `docker compose down` (agrega `--volumes` para borrar la base).

**Dockerfiles (IE1).** Cada microservicio usa un build multi-etapa: la etapa `maven:3.9-eclipse-temurin-21` descarga dependencias en una capa aparte (caché de BuildKit) y compila; la imagen final es `eclipse-temurin:21-jre` (sólo JRE), corre con un usuario sin privilegios (UID 10001), expone un único puerto y tiene `HEALTHCHECK` contra `/actuator/health`. El `.dockerignore` excluye `target/`, `.git` y archivos `.env`.

## 2. Docker Swarm

### Archivos

| Archivo | Uso |
|---|---|
| [infra/swarm/docker-compose.yml](infra/swarm/docker-compose.yml) | Stack `sf`: MySQL con volumen persistente, router nginx (2 réplicas, malla de ingreso en 8080) y los 4 microservicios. Red overlay cifrada, secretos de Swarm, límites de memoria, `update_config` con `start-first` y `rollback`. |
| [infra/swarm/docker-compose.local.yml](infra/swarm/docker-compose.local.yml) | Ajustes para un Swarm de un solo nodo (sin SQS). |
| [infra/swarm/manager.sh](infra/swarm/manager.sh) | Inicializa el manager (`docker swarm init --advertise-addr`) y le pone las etiquetas `siniestro_datos=true` y `siniestro_zona=manager`. |
| [infra/swarm/worker.sh](infra/swarm/worker.sh) | Une un nodo como worker con el token del manager. |
| [infra/swarm/deploy.sh](infra/swarm/deploy.sh) | Crea los secretos, hace login en ECR, ejecuta `docker stack deploy` y espera que todas las réplicas tengan la versión nueva. |
| [infra/swarm/local.sh](infra/swarm/local.sh) | Todo lo anterior en tu PC con Docker Desktop (un nodo). |
| [infra/swarm/mysql-init.sh](infra/swarm/mysql-init.sh) | Crea los 4 esquemas y un usuario de MySQL por microservicio. |
| [infra/swarm/nginx.conf](infra/swarm/nginx.conf) | Router: envía cada prefijo `/api/v1/...` al servicio de Swarm correspondiente. |

### Desplegar en un Swarm local (Docker Desktop)

```bash
bash infra/swarm/local.sh          # init + build + secretos + docker stack deploy
docker node ls
docker stack services sf
docker service ps sf_ms-denuncias
curl http://localhost:8080/ready/denuncias
bash infra/swarm/local.sh --bajar  # docker stack rm sf
```

### Añadir nodos manager y worker

```bash
# 1. En el primer nodo (queda como manager/líder)
docker swarm init --advertise-addr IP_PRIVADA_MANAGER

# 2. En el manager, obtener el comando de unión según el rol
docker swarm join-token worker
docker swarm join-token manager

# 3. En cada nodo nuevo (misma red; puertos 2377/tcp, 7946/tcp-udp y 4789/udp abiertos entre nodos)
docker swarm join --token SWMTKN-... IP_PRIVADA_MANAGER:2377

# 4. Verificar y rotar el token una vez usado
docker node ls
docker swarm join-token --rotate worker

# Opcional: promover un worker a manager (para quórum usar 3 managers)
docker node promote NOMBRE_NODO
```

En AWS esto lo hace el pipeline: [deploy.sh](infra/aws/deploy.sh) ejecuta `manager.sh` en la EC2 manager y `worker.sh` en la EC2 worker mediante Systems Manager, sin abrir SSH.

### Escalar (IE8)

```bash
docker service scale sf_ms-denuncias=3
docker service ps sf_ms-denuncias        # muestra en qué nodo corre cada réplica
docker service scale sf_ms-denuncias=1
```

En AWS, [scripts/escalar-aws.sh](scripts/escalar-aws.sh) escala por SSM mientras envía solicitudes concurrentes al gateway y verifica que todas respondan HTTP 200:

```bash
bash scripts/escalar-aws.sh ms-denuncias 2
bash scripts/escalar-aws.sh ms-denuncias 1
```

### Decisiones técnicas (IE9)

- **Escalabilidad:** los microservicios no guardan estado en memoria (JWT, base externa), así que se pueden replicar; el router nginx resuelve el nombre del servicio con el DNS de Swarm, que reparte entre réplicas. `spread` por la etiqueta `siniestro_zona` distribuye las réplicas entre manager y worker.
- **Disponibilidad:** `restart_policy: any` levanta tareas caídas; `update_config` con `order: start-first` y `failure_action: rollback` hace despliegues sin corte y vuelve atrás si la versión nueva no arranca; el router tiene 2 réplicas en nodos distintos (`max_replicas_per_node: 1`).
- **Mantenibilidad y seguridad:** imágenes etiquetadas con el SHA del commit (trazabilidad, ECR inmutable); contraseñas como *Docker secrets* (no en variables ni en el repositorio); red overlay cifrada; MySQL fijado al nodo con el volumen (`node.labels.siniestro_datos == true`).
- **Límites conocidos:** con un solo manager, la base y el control del clúster son un punto único de falla. En producción se usarían 3 managers, Amazon RDS Multi-AZ y un balanceador redundante.

## 3. CI/CD con GitHub Actions (IE4, IE5, IE6)

Workflow: [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml). Se dispara con cada push o pull request a `main` y `develop`, o manualmente.

| Job | Etapas |
|---|---|
| `java` (matriz de 4) | JDK 21 + caché Maven → `mvnw -B verify` (compila y ejecuta las pruebas de cada microservicio) |
| `integracion` | Pruebas unitarias de las Lambdas → `docker compose up --build --wait` → prueba de punta a punta con `scripts/prueba-e2e.py` |
| `despliegue` (sólo `main` y con `AWS_DEPLOY_ENABLED=true`) | **Provisión** ([provision.sh](infra/aws/provision.sh): bucket S3 de artefactos, parámetro SSM y stack CloudFormation con EC2, ECR, SQS + DLQ, Lambdas y API Gateway) → **build y push** de las 4 imágenes a ECR con el SHA del commit → **despliegue en Swarm** por SSM ([deploy.sh](infra/aws/deploy.sh)) → **verificación** HTTPS → SQS → Lambda → Swarm |

Si una prueba falla, el job `despliegue` no se ejecuta (`needs: [java, integracion]`).

La primera ejecución del despliegue crea toda la infraestructura y tarda entre 25 y 40 minutos; las siguientes sólo actualizan las imágenes y el stack de Swarm. La URL pública queda en **CloudFormation → siniestrofacil-ev3 → Outputs → GatewayUrl** y en el log del paso *Desplegar en Swarm*.

Configuración en **Settings → Secrets and variables → Actions** (detalle en [docs/despliegue-aws.md](docs/despliegue-aws.md)):

| Tipo | Nombre |
|---|---|
| Variables | `AWS_ACCOUNT_ID`, `AWS_REGION` (`us-east-1`), `AWS_DEPLOY_ENABLED` (`true`) |
| Secrets | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` (de AWS Details del Learner Lab, caducan con la sesión), `DEMO_PASSWORD` |

## 4. Cola, API Gateway y función serverless en AWS

- **Cola (IE11, IE14):** `siniestrofacil-ev3-denuncias` (SQS Standard, cifrada, visibility timeout 120 s) con DLQ `siniestrofacil-ev3-denuncias-dlq` tras 5 recepciones y alarma de CloudWatch. Desacopla el registro de la denuncia (respuesta inmediata al asegurado) de la validación de póliza y asignación de taller, que dependen de otros servicios.
- **API Gateway (IE12):** HTTP API `siniestrofacil-ev3-gateway` con rutas `POST /api/v1/auth/login` y `GET /health` públicas, y `ANY /api/v1/{proxy+}` protegida por un autorizador Lambda que valida el JWT. Throttling de 15 req/s (ráfaga 30).
- **Serverless (IE10, IE13):** ver [serverless/README.md](serverless/README.md) para el código, la configuración, el despliegue y las pruebas.
- **Postman:** [colección del gateway](postman/SiniestroFacil-EV3-AWS.postman_collection.json). Configura `gatewayUrl` (output `GatewayUrl` del stack) y `demoPassword`. Casos: 01 salud, 02-04 seguridad, 05-08 flujo válido y póliza inexistente, 09 procesador privado, 10-13 póliza que no cubre el siniestro (otro vehículo o fuera de la vigencia).

Prueba completa en la nube (IE15):

```bash
export DEMO_PASSWORD=...   # el mismo secreto del repositorio
python3 scripts/prueba-e2e.py --gateway https://XXXX.execute-api.us-east-1.amazonaws.com
```

## 5. Flujo de trabajo Git

`main` (versiones entregadas) ← `develop` (integración) ← `feature/*` (una rama por funcionalidad). La EP2 quedó en el tag `v1.0.0`; la EP3 se integró desde `feature/ev3-integracion` (`v2.0.0`) y las correcciones finales desde `feature/correcciones-et` (`v3.0.0`).
