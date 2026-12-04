# Funciones serverless (AWS Lambda) · SiniestroFácil

Código fuente: [handler.py](handler.py) (Python 3.12, sólo biblioteca estándar, sin dependencias externas).
Pruebas: [test_handler.py](test_handler.py).

Un mismo paquete `handler.zip` contiene tres funciones. Cada una se registra en Lambda con un *handler* distinto:

| Función (CloudFormation) | Handler | Disparador | Qué hace |
|---|---|---|---|
| `QueueConsumer` | `handler.worker` | SQS `siniestrofacil-ev3-denuncias` (lotes de 1, concurrencia máx. 4) | Lee el evento `DenunciaRegistrada`, valida su forma y llama a `POST /api/v1/procesador/denuncias/{id}?folioEvento=...` en ms-denuncias. Ese procesador valida la póliza en ms-polizas y pide taller en ms-talleres. |
| `GatewayAuthorizerFunction` | `handler.authorizer` | API Gateway (autorizador `REQUEST`) | Lee el `Authorization: Bearer`, lo valida contra `GET /api/v1/auth/validar` de ms-auth-usuarios y devuelve el rol, RUT y taller del usuario. |
| `GatewayProxyFunction` | `handler.proxy` | API Gateway (integración `AWS_PROXY`) | Publica sólo las rutas permitidas, aplica permisos por rol (ASEGURADO sólo registra y consulta sus propios folios) y reenvía la petición al router de Swarm por IP privada. `GET /health` resume el estado de los cuatro microservicios. |

## Flujo productor → cola → consumidor

1. El asegurado registra una denuncia por el API Gateway. ms-denuncias (productor) guarda la denuncia y el evento en la misma transacción (tabla `denuncia_eventos`, patrón *outbox*) y responde **201** con el folio en estado `RECIBIDA`.
2. Un proceso programado de ms-denuncias envía el evento a SQS: `{"version":1,"tipo":"DenunciaRegistrada","denunciaId":15,"folio":"SF-20261204-1A2B3C4D"}`.
3. SQS invoca `handler.worker` (consumidor). La denuncia termina en `TALLER_ASIGNADO` o `RECHAZADA`.
4. Si no hay capacidad (`PENDIENTE_TALLER`) o un microservicio no responde, la función reporta el mensaje en `batchItemFailures` y SQS lo reintenta después del *visibility timeout* (120 s). Al quinto intento el mensaje pasa a la DLQ `siniestrofacil-ev3-denuncias-dlq`, que tiene una alarma de CloudWatch.
5. La entrega puede repetirse: el procesador recibe el folio del evento y ms-talleres (cabecera `X-Idempotencia`) devuelve la asignación ya creada, así no se duplica.

## Configuración

| Parámetro | Valor |
|---|---|
| Runtime | `python3.12` |
| Memoria / timeout | 192 MB; 20 s (consumidor), 12 s (autorizador), 15 s (proxy) |
| Variable de entorno | `ROUTER_URL=http://IP_PRIVADA_MANAGER:8080` (la completa CloudFormation) |
| Red | VPC del laboratorio, grupo `LambdaSecurityGroup`; el grupo de Swarm sólo acepta el puerto 8080 desde ese grupo |
| Rol | `LabRole` de AWS Academy (logs, SQS y red VPC) |
| Logs | CloudWatch `/aws/lambda/siniestrofacil-ev3-QueueConsumer-...`, con `folio=... mensaje=... estado=...` |

Toda la configuración está declarada en [infra/aws/template.yml](../infra/aws/template.yml) (recursos `QueueConsumer`, `QueueSource`, `GatewayAuthorizerFunction`, `GatewayProxyFunction`, `HttpApi`, `JwtAuthorizer` y rutas).

## Desplegar

**Automático (recomendado):** cada push a `main` con la variable `AWS_DEPLOY_ENABLED=true` ejecuta el job *despliegue* del workflow. [provision.sh](../infra/aws/provision.sh) empaqueta `handler.py` en `handler.zip`, lo sube al bucket `sf-ev3-<cuenta>-<región>` y crea o actualiza el stack de CloudFormation con las tres funciones.

**Manual** (Git Bash o CloudShell con las credenciales del Learner Lab):

```bash
export AWS_REGION=us-east-1 AWS_ACCOUNT_ID=123456789012 IMAGE_TAG=manual DEMO_PASSWORD=Clave-Demo-2026
bash infra/aws/provision.sh
```

Para actualizar sólo el código de la función consumidora:

```bash
python3 -m zipfile -c handler.zip serverless/handler.py
aws lambda update-function-code --function-name "$(aws cloudformation describe-stacks \
  --stack-name siniestrofacil-ev3 --query "Stacks[0].Outputs[?OutputKey=='ConsumerName'].OutputValue" \
  --output text)" --zip-file fileb://handler.zip
```

## Probar

Pruebas unitarias (también corren en el pipeline):

```bash
python3 -B -m unittest discover -s serverless -v
```

Prueba en la nube de punta a punta (login → denuncia → SQS → Lambda → estado final):

```bash
export DEMO_PASSWORD=Clave-Demo-2026
python3 scripts/prueba-e2e.py --gateway https://XXXX.execute-api.us-east-1.amazonaws.com
```

Prueba manual de la consumidora desde la consola (Lambda → Test), con un id y folio reales:

```json
{"Records":[{"messageId":"prueba-1","body":"{\"version\":1,\"tipo\":\"DenunciaRegistrada\",\"denunciaId\":1,\"folio\":\"SF-20261204-1A2B3C4D\"}"}]}
```

Respuesta esperada: `{"batchItemFailures": []}` y en CloudWatch la línea `folio=SF-... estado=TALLER_ASIGNADO` (o `RECHAZADA`).
