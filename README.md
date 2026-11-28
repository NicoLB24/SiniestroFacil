# SiniestroFácil · Evaluación Parcial 3

JVY0101 · Java: Diseño y Construcción de Soluciones Nativas en Nube · Duoc UC

Integrantes de la EV2: Nicolás López y Pablo Velásquez.
Base de trabajo: [EV2, commit e9f2c67](https://github.com/NicoLB24/SiniestroFacil/tree/e9f2c670019f2e1003199b1e18b3edc42a82eb1c).

El asegurado ingresa una denuncia y recibe un folio con estado **RECIBIDA**. El procesamiento continúa en segundo plano. Si la póliza está vigente y hay capacidad, la denuncia pasa a **TALLER_ASIGNADO**. Si la póliza no existe o está vencida, pasa a **RECHAZADA**. Si no hay capacidad, queda **PENDIENTE_TALLER** y la cola reintenta la operación.

## Arquitectura

| Componente | Responsabilidad |
|---|---|
| [ms-auth-usuarios](ms-auth-usuarios) · 8081 | Identidad, login, JWT y roles actuales |
| [ms-polizas](ms-polizas) · 8082 | Pólizas, coberturas y vigencia |
| [ms-denuncias](ms-denuncias) · 8083 | Registro, folio, bandeja de salida y procesamiento |
| [ms-talleres](ms-talleres) · 8084 | Talleres, asignaciones y recepción |
| [AWS Lambda](serverless) | Consume SQS, autoriza llamadas y conecta el gateway con la red privada |
| [CloudFormation y Swarm](infra) | Infraestructura declarativa, imágenes ECR y despliegue distribuido |

    Cliente HTTPS → API Gateway → Lambda autorizadora y Lambda proxy → Swarm
                                                                  ├─ auth / usuarios
                                                                  ├─ pólizas
                                                                  ├─ talleres
                                                                  └─ denuncias → SQS → Lambda consumidora
                                                                                        ↓
                                                      procesador interno de denuncias → pólizas y talleres

La denuncia y su evento se escriben en la misma transacción de MySQL. SQS sólo recibe el identificador y el folio. Las réplicas despachan eventos con bloqueo de filas y los eliminan de la bandeja al recibir el acuse. La entrega puede repetirse, por lo que el procesador comprueba el folio y recupera la asignación existente. La cola envía a DLQ los mensajes que agotan cinco recepciones.

El gateway publica login y salud. Las rutas de negocio requieren un JWT válido y verifican el rol. Un asegurado registra denuncias con su propio RUT y consulta sus propios folios. Un taller puede listar sus denuncias asignadas. La red de Swarm restringe los accesos de backend y la ruta del procesador sólo se invoca desde la red privada. El laboratorio usa datos sintéticos.

## Ejecutar localmente

Requisitos: Git y Docker Desktop con contenedores Linux. Para ejecutar el script de prueba se necesita Python 3. La configuración de prueba usa cuatro esquemas de MySQL. Docker Desktop debe disponer de memoria suficiente para MySQL y cuatro JVM.

```bash
git clone https://github.com/user002302/java.git
cd java
docker compose up --build --wait --wait-timeout 300
docker compose ps
python scripts/prueba-e2e.py
```

En PowerShell, también se puede usar `py -3 scripts/prueba-e2e.py`. La prueba consulta `actuator/health` en todos los puertos, hace login, registra dos denuncias y verifica asignación y rechazo. En local se acciona el procesador con el endpoint interno de la EV2. En AWS se acciona automáticamente por SQS y Lambda.

- [Colección Postman local de la EV2](postman/SiniestroFacil.postman_collection.json). Usa los puertos 8081–8084.
- [Colección Postman del API Gateway](postman/SiniestroFacil-EV3-AWS.postman_collection.json). Configura `gatewayUrl` y `demoPassword` como valores locales de la colección.
- Swagger local por servicio en `http://127.0.0.1:808X/swagger-ui.html`.
- Para apagar los contenedores conservando la base local: `docker compose down`.

Cada proyecto incluye Maven Wrapper. Por ejemplo, ejecuta `mvnw.cmd verify` desde `ms-denuncias` en Windows o `bash mvnw verify` en Linux con JDK 21.

## Desplegar y presentar

- [Guía AWS Academy y Docker Swarm](docs/despliegue-aws.md)
- [Rúbrica, comprobaciones y guion del video](docs/rubrica-y-guion.md)
- [Workflow de GitHub Actions](.github/workflows/ci-cd.yml)
- [Infraestructura de AWS](infra/aws/template.yml)
- [Stack Docker Swarm](infra/swarm/docker-compose.yml)

La configuración de AWS requiere acceso al laboratorio y la autorización de GitHub Actions. Las correcciones específicas que haya indicado el docente se deben contrastar con su retroalimentación de la EV2.
