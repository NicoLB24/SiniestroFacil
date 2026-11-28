# EV3 · Rúbrica y demostración

La evaluación es en pareja. El encargo de código representa 50% y la presentación 50%. La EV3 representa 40% de la asignatura, según la pauta entregada. El video debe durar de 3 a 8 minutos y llevar la voz clara de ambos integrantes.

## Evidencia por indicador

| Indicador | Evidencia que preparar |
|---|---|
| IE1 · 10% | Dockerfiles de los cuatro servicios. Muestra compilación multietapa, runtime Java 21, usuario sin privilegios y health checks. |
| IE4 · 10% | Workflow en `.github/workflows/ci-cd.yml`. Muestra build, pruebas y despliegue en el historial de Actions. |
| IE5 · 10% | Etapa de provisión y `infra/aws/template.yml`. Muestra EC2, ECR, SQS, DLQ, Lambda y API Gateway. |
| IE7 · 10% | Stack, scripts, documentación y salida de `docker node ls` con manager y worker. |
| IE10 · 10% | `serverless/handler.py`, event source mapping SQS, prueba unitaria y logs del consumidor. |
| IE2 · 5% | `docker compose ps` y Postman o `/actuator/health` de los cuatro microservicios locales. |
| IE3 · 5% | Explica Docker Compose y la versión Swarm. Muestra `docker stack services sf`. |
| IE6 · 5% | Graba un commit/push, ejecución de Actions y `/health` en el gateway tras el deploy. |
| IE8 · 5% | Escala denuncias y pólizas 1→2→1. Muestra las tareas y las peticiones durante el cambio. |
| IE9 · 5% | Explica las réplicas, los health checks, la red overlay, la base persistente y los límites de la topología de laboratorio. |
| IE11 · 6% | Muestra la creación de SQS y explica el folio inmediato y la asignación asíncrona. |
| IE12 · 4% | API Gateway con login público, rutas protegidas y HTTP 401 sin token. Demuestra el rol del asegurado. |
| IE13 · 5% | Muestra la Lambda consumidora, el evento de SQS y la llamada al procesador de denuncias. |
| IE14 · 2% | Correlaciona el folio, el ID de mensaje en SQS y la ejecución en CloudWatch. |
| IE15 · 3% | Ejecuta las pruebas válidas e inválidas. Comprueba la respuesta bajo carga mientras escalas. |
| IE16 · 3% | Introducción, recorrido ordenado de la solicitud y cierre que muestre el resultado. |
| IE17 · 2% | Ambas voces con volumen estable, sin ruido que interrumpa. |

## Guion de 6 minutos

| Tiempo | Voz | Pantalla y relato |
|---|---|---|
| 0:00–0:35 | Integrante 1 | Presentar SiniestroFácil, las cuatro responsabilidades y el objetivo del folio inmediato. |
| 0:35–1:25 | Integrante 1 | Mostrar Dockerfiles, `docker compose ps` y respuestas de los cuatro servicios locales. |
| 1:25–2:20 | Integrante 1 | Mostrar commit/push y ejecución de GitHub Actions. Indicar dónde se provisionan cola, Lambdas y gateway. |
| 2:20–3:20 | Integrante 2 | Mostrar Swarm, manager y worker. Escalar réplicas y revisar los resultados HTTP durante el cambio. |
| 3:20–5:25 | Integrante 2 | Postman contra API Gateway. Mostrar 401, login, 201, folio, mensaje SQS, log Lambda, estado final y rechazo de póliza. |
| 5:25–6:00 | Ambas voces | Resumir el recorrido, justificar la topología y señalar las capacidades y límites comprobados. |

Prepara la evidencia con ejecuciones reales. Si el pipeline tarda más que el tiempo del video, graba el inicio y el resultado del mismo run y une ambos fragmentos durante la edición.

## Entrega

Publica el código y adjunta los enlaces del [repositorio](https://github.com/user002302/java), sus carpetas de microservicios y las rutas de Actions, infraestructura, Lambda y Postman. La pauta usa la expresión «varios enlaces a Github». Se optó por un repositorio con enlaces directos a componentes. Confirma con el docente si espera repositorios separados. El MP4 y los enlaces se entregan en AVA, con copia al correo del docente según su plazo.
