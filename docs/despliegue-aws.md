# Desplegar en AWS Academy Learner Lab

Laboratorio identificado para el ramo: **182613**. Selecciona esa tarjeta, pulsa **Start Lab**, abre **AWS** y confirma la cuenta y la región. El número del laboratorio y el ID AWS de 12 dígitos son distintos.

## 1. Preparar GitHub Actions

En el repositorio, abre **Settings → Secrets and variables → Actions**.

| Tipo | Nombre | Valor |
|---|---|---|
| Variable | `AWS_ACCOUNT_ID` | ID de 12 dígitos de la cuenta AWS activa. El script detiene el despliegue si la sesión corresponde a otra cuenta. |
| Variable | `AWS_REGION` | Región permitida en las instrucciones del laboratorio. El valor predeterminado es `us-east-1`. |
| Variable | `AWS_DEPLOY_ENABLED` | `true` al habilitar el despliegue. La integración continua funciona sin esta variable. |
| Secret | `AWS_ACCESS_KEY_ID` | Valor temporal del panel AWS Details de la sesión de Learner Lab. |
| Secret | `AWS_SECRET_ACCESS_KEY` | Valor temporal de la misma sesión. |
| Secret | `AWS_SESSION_TOKEN` | Token temporal de la misma sesión. |
| Secret | `DEMO_PASSWORD` | Clave propia de 12 a 64 caracteres. Usa letras, números, guiones o guiones bajos. |

La sesión caduca. Renueva los tres secretos cuando AWS entregue otra sesión y conserva la misma clave de demostración para la vida del volumen MySQL. Evita introducir credenciales en el repositorio, Postman exportado o el video. En Learner Lab se reutilizan `LabRole` y `LabInstanceProfile`. Los permisos efectivos los determina el laboratorio. El stack requiere que el perfil pueda usar SSM, leer el bucket, obtener las imágenes de ECR y enviar mensajes a SQS. El rol de Lambda necesita red VPC, CloudWatch Logs y permisos para consumir SQS. Si la política educativa deniega una operación, revisa las instrucciones del laboratorio y el evento AWS correspondiente con el docente.

GitHub Actions prueba Java, Lambda y Docker Compose en cada push a `main`. Con el deploy habilitado, comprueba la cuenta, prepara los artefactos y crea o actualiza el stack CloudFormation con dos instancias, ECR, SQS, DLQ, Lambdas y API Gateway. Luego publica las imágenes con el SHA del commit, ejecuta el despliegue Swarm mediante Systems Manager y prueba el recorrido HTTPS → SQS → Lambda → Swarm.

El stack usa la VPC predeterminada y dos subredes públicas en zonas distintas para que EC2 alcance SSM, ECR y SQS. Los grupos de seguridad no aceptan conexiones entrantes desde Internet. Las Lambdas acceden al router Swarm por IP privada. El tamaño inicial por nodo es `t3.medium`. Para una VPC custom, instancia o roles distintos, define las variables `VPC_ID`, `SUBNET_IDS`, `INSTANCE_TYPE`, `INSTANCE_PROFILE` y `LAMBDA_ROLE_ARN` en el entorno de ejecución de `infra/aws/provision.sh`. El bucket de artefactos usa bloqueo de acceso público.

## 2. Verificar el despliegue

1. En **Actions**, abre **EV3 - CI y despliegue** y revisa el resumen de las cuatro pruebas Java y del job de despliegue.
2. En **CloudFormation → siniestrofacil-ev3 → Outputs**, copia `GatewayUrl`. `GET /health` debe indicar `UP` para los cuatro servicios.
3. Ejecuta en Postman la [colección AWS](../postman/SiniestroFacil-EV3-AWS.postman_collection.json). La aceptación debe devolver HTTP 201 y folio en estado `RECIBIDA`. Consulta por folio hasta ver `TALLER_ASIGNADO` o `RECHAZADA`.
4. En **SQS**, abre la cola de denuncias y la DLQ. En **CloudWatch Logs**, abre los logs de la Lambda consumidora. Busca el folio y el ID de mensaje. Los mensajes procesados se eliminan de la cola.
5. En **Systems Manager → Run Command** o una sesión autorizada en el manager, ejecuta `docker node ls`, `docker stack services sf` y `docker service ps sf_ms-denuncias`. Muestra el manager y el worker en estado Ready.

Para repetir el recorrido desde un entorno con Python y AWS CLI configurada, exporta `DEMO_PASSWORD` y ejecuta `python3 scripts/prueba-e2e.py --gateway "$GATEWAY_URL"`. El script libera la capacidad del taller usada en su caso válido mediante las operaciones normales de recepción y finalización.

## 3. Administrar el clúster y mostrar el escalado

El pipeline usa [manager.sh](../infra/swarm/manager.sh) y [worker.sh](../infra/swarm/worker.sh). Las órdenes equivalentes para incorporar otro nodo desde la VPC son:

```bash
# Inicialización del manager.
docker swarm init --advertise-addr IP_PRIVADA_MANAGER

# En el manager, obtiene el comando según el rol.
docker swarm join-token worker
docker swarm join-token manager

# En el nodo nuevo, ejecuta el comando del rol elegido en la misma VPC.
docker swarm join --token TOKEN IP_PRIVADA_MANAGER:2377

# Comprueba la membresía. Rota el token después de usarlo.
docker node ls
docker swarm join-token --rotate -q worker
```

La configuración inicial tiene un manager y un worker. El manager aloja el volumen MySQL persistente, mientras que las aplicaciones pueden distribuirse entre los nodos. El router usa dos réplicas con malla de ingreso. La topología de práctica tiene un punto único en el manager para el control, la base y la IP de entrada de Lambda. Un despliegue de alta disponibilidad requeriría quorum de managers, una entrada redundante y una base administrada con failover. Swarm mantiene el número de réplicas solicitado y reubica tareas según la capacidad y las restricciones.

Con el laboratorio activo y AWS CLI en un entorno Bash con `jq`, ejecuta:

```bash
bash scripts/escalar-aws.sh ms-denuncias 2
bash scripts/escalar-aws.sh ms-polizas 2
bash scripts/escalar-aws.sh ms-denuncias 1
bash scripts/escalar-aws.sh ms-polizas 1
```

El script ejecuta solicitudes concurrentes mientras el manager cambia las réplicas y verifica HTTP 200. Muestra también la salida de `docker service ps` para ver en qué nodos se ejecutan. Ajusta sólo a la capacidad disponible del laboratorio.

## 4. Cerrar la práctica

Detén el laboratorio al terminar. Si ya no requieres evidencias ni datos, puedes eliminar el stack `siniestrofacil-ev3` desde CloudFormation. Revisar también el bucket `sf-ev3-ID_CUENTA-REGIÓN` y el parámetro `/siniestrofacil-ev3/demo-password`, que se crean fuera del stack. Elimina recursos sólo después de guardar la evidencia y confirmar que se trata del laboratorio correcto.
